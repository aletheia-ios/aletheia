//
//  BubbleFinder.swift
//  aletheia
//
//  Created by Angelo Carasig on 4/9/2026.
//

import CoreML
import UIKit
import Vision

actor BubbleFinder {
    static let shared = BubbleFinder()

    private enum Detection {
        static let trace = true

        static let queries = 300
        static let classes = 3

        static let bubble = 0
        static let textBubble = 1
        static let textFree = 2

        static let overlap = 0.55

        static let ellipse = 16
    }

    private var model: MLModel?
    private var constraint: MLImageConstraint?

    func find(in page: UIImage) async throws -> [[CGPoint]] {
        guard let image = page.cgImage else { throw TranslationError.notDrawable }

        let clock = ContinuousClock()
        let opened = clock.now

        let (model, constraint) = try await prepared()
        let ready = clock.now

        let feature = try MLFeatureValue(
            cgImage: image,
            constraint: constraint,
            options: [.cropAndScale: VNImageCropAndScaleOption.scaleFill.rawValue]
        )

        let output = try await model.prediction(
            from: try MLDictionaryFeatureProvider(dictionary: ["image": feature]))

        guard
            let logits = output.featureValue(for: "logits")?.multiArrayValue,
            let boxes = output.featureValue(for: "boxes")?.multiArrayValue
        else {
            AppLog.shared.log(
                "detector returned no logits or boxes", level: .error, category: "wand")
            throw TranslationError.undetectable
        }

        let confidence = TranslationConfiguration.confidence

        let candidates: [Candidate]

        switch (logits.dataType, boxes.dataType) {
        case (.float16, .float16):
            candidates = decode(logits, boxes, as: Float16.self, above: confidence)
        case (.float32, .float32):
            candidates = decode(logits, boxes, as: Float.self, above: confidence)
        default:
            AppLog.shared.log(
                "detector output is \(logits.dataType.rawValue)/\(boxes.dataType.rawValue), "
                    + "expected fp16 or fp32",
                level: .error,
                category: "wand"
            )
            throw TranslationError.undetectable
        }
        let kept = resolved(candidates)

        trace("logits \(logits.shape) strides \(logits.strides)")

        trace(
            "\(page.size.width)x\(page.size.height)pt, threshold "
                + String(format: "%.2f", confidence)
                + " - \(candidates.count) over threshold, \(kept.count) after resolving"
                + " (load \(ms(ready - opened))ms, total \(ms(clock.now - opened))ms)"
                + (Thread.isMainThread ? " ON MAIN THREAD" : " off main")
        )

        for candidate in kept {
            trace(
                "+ \(candidate.name) \(String(format: "%.2f", candidate.score)) "
                    + rect(candidate.box))
        }

        return ordered(kept).map {
            stroke(for: $0.box, rounded: $0.kind == Detection.bubble)
        }
    }

    private func prepared() async throws -> (MLModel, MLImageConstraint) {
        if let model, let constraint { return (model, constraint) }

        do {
            let url = try await DetectorPack.compiled()

            let configuration = MLModelConfiguration()
            configuration.computeUnits = .cpuAndNeuralEngine

            let loaded = try MLModel(contentsOf: url, configuration: configuration)

            guard
                let imageConstraint = loaded.modelDescription
                    .inputDescriptionsByName["image"]?.imageConstraint
            else { throw TranslationError.undetectable }

            model = loaded
            constraint = imageConstraint

            return (loaded, imageConstraint)
        } catch {
            AppLog.shared.log(
                "detector unavailable - \(error)", level: .error, category: "wand")
            throw TranslationError.undetectable
        }
    }

    private struct Candidate {
        let kind: Int
        let score: Double
        let box: CGRect

        var name: String {
            switch kind {
            case Detection.bubble: "bubble"
            case Detection.textBubble: "text_bubble"
            default: "text_free"
            }
        }
    }

    private func decode<Scalar: BinaryFloatingPoint & MLShapedArrayScalar>(
        _ logits: MLMultiArray,
        _ boxes: MLMultiArray,
        as scalar: Scalar.Type,
        above confidence: Double
    ) -> [Candidate] {
        let scoreStride = logits.strides.map(\.intValue)
        let boxStride = boxes.strides.map(\.intValue)

        return logits.withUnsafeBufferPointer(ofType: Scalar.self) { scores in
            boxes.withUnsafeBufferPointer(ofType: Scalar.self) { corners in
                var found: [Candidate] = []

                for query in 0..<Detection.queries {
                    var kind = 0
                    var peak = -Scalar.greatestFiniteMagnitude

                    for index in 0..<Detection.classes {
                        let value = scores[query * scoreStride[1] + index * scoreStride[2]]
                        if value > peak {
                            peak = value
                            kind = index
                        }
                    }

                    let score = 1 / (1 + exp(-Double(peak)))
                    guard score > confidence else { continue }

                    let base = query * boxStride[1]
                    let width = CGFloat(corners[base + 2 * boxStride[2]])
                    let height = CGFloat(corners[base + 3 * boxStride[2]])

                    let box = CGRect(
                        x: CGFloat(corners[base]) - width / 2,
                        y: CGFloat(corners[base + boxStride[2]]) - height / 2,
                        width: width,
                        height: height
                    ).intersection(CGRect(x: 0, y: 0, width: 1, height: 1))

                    guard !box.isNull, box.width > 0, box.height > 0 else { continue }

                    found.append(Candidate(kind: kind, score: score, box: box))
                }

                return found
            }
        }
    }

    private func resolved(_ candidates: [Candidate]) -> [Candidate] {
        let bubbles = deduplicated(candidates.filter { $0.kind == Detection.bubble })
        let texts = deduplicated(candidates.filter { $0.kind == Detection.textBubble })
        let free = deduplicated(candidates.filter { $0.kind == Detection.textFree })

        var kept: [Candidate] = []
        var claimed = Set<Int>()

        for bubble in bubbles {
            let inside = texts.indices.filter {
                bubble.box.contains(CGPoint(x: texts[$0].box.midX, y: texts[$0].box.midY))
            }

            claimed.formUnion(inside)

            if inside.count > 1 {
                kept += inside.map { texts[$0] }
            } else {
                kept.append(bubble)
            }
        }

        kept += texts.indices.filter { !claimed.contains($0) }.map { texts[$0] }
        kept += free

        return kept
    }

    private func deduplicated(_ candidates: [Candidate]) -> [Candidate] {
        var kept: [Candidate] = []

        for candidate in candidates.sorted(by: { $0.score > $1.score }) {
            let twin = kept.contains { other in
                let overlap = other.box.intersection(candidate.box)
                guard !overlap.isNull else { return false }

                let union =
                    other.box.width * other.box.height
                    + candidate.box.width * candidate.box.height
                    - overlap.width * overlap.height

                return union > 0 && (overlap.width * overlap.height) / union >= Detection.overlap
            }

            guard !twin else { continue }
            kept.append(candidate)
        }

        return kept
    }

    private func stroke(for box: CGRect, rounded: Bool) -> [CGPoint] {
        guard rounded else {
            return [
                CGPoint(x: box.minX, y: box.minY),
                CGPoint(x: box.maxX, y: box.minY),
                CGPoint(x: box.maxX, y: box.maxY),
                CGPoint(x: box.minX, y: box.maxY),
            ]
        }

        return (0..<Detection.ellipse).map { step in
            let angle = 2 * Double.pi * Double(step) / Double(Detection.ellipse)
            return CGPoint(
                x: box.midX + box.width / 2 * cos(angle),
                y: box.midY + box.height / 2 * sin(angle)
            )
        }
    }

    private func ordered(_ candidates: [Candidate]) -> [Candidate] {
        candidates.sorted {
            $0.box.minY == $1.box.minY ? $0.box.minX < $1.box.minX : $0.box.minY < $1.box.minY
        }
    }

    private func trace(_ message: @autoclosure () -> String) {
        guard Detection.trace else { return }
        AppLog.shared.log(message(), level: .debug, category: "wand")
    }

    private func ms(_ duration: Duration) -> Int {
        Int(duration.components.seconds) * 1000
            + Int(Double(duration.components.attoseconds) / 1e15)
    }

    private func rect(_ box: CGRect) -> String {
        String(
            format: "box(%.3f,%.3f %.3fx%.3f)", box.minX, box.minY, box.width, box.height)
    }
}
