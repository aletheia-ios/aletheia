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
        static let side = 640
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
    private var revision: URL?
    private var removing = false

    func prepare() async throws {
        guard !removing else { throw CancellationError() }
        let url = try await PanelDetector.shared.compiled()
        guard !removing else { throw CancellationError() }
        guard revision != url else { return }
        model = nil
        constraint = nil
        revision = nil
        let configuration = MLModelConfiguration()
        configuration.computeUnits = .cpuAndNeuralEngine
        let loaded: MLModel
        do {
            loaded = try MLModel(contentsOf: url, configuration: configuration)
        } catch {
            throw ModelError.load(error)
        }
        constraint = try Self.validated(loaded)
        model = loaded
        revision = url
    }

    static func validated(_ model: MLModel) throws -> MLImageConstraint {
        let description = model.modelDescription
        let metadata = description.metadata[.creatorDefinedKey] as? [String: String] ?? [:]
        guard metadata["contract"] == PanelDetector.model.contract else {
            throw ModelError.unsupportedContract(found: metadata["contract"])
        }
        guard let image = description.inputDescriptionsByName["image"]?.imageConstraint,
              let logits = description.outputDescriptionsByName["logits"]?.multiArrayConstraint,
              let boxes = description.outputDescriptionsByName["boxes"]?.multiArrayConstraint
        else { throw ModelError.malformed("missing an image input or a logits or boxes output") }
        guard image.pixelsWide == Detection.side, image.pixelsHigh == Detection.side else {
            throw ModelError.malformed(
                "image \(image.pixelsWide)x\(image.pixelsHigh), expected \(Detection.side)x\(Detection.side)")
        }
        for (name, array, expected) in [
            ("logits", logits, [1, Detection.queries, Detection.classes]),
            ("boxes", boxes, [1, Detection.queries, 4]),
        ] where array.shape.map(\.intValue) != expected {
            throw ModelError.malformed(
                "\(name) shape \(array.shape.map(\.intValue)), expected \(expected)")
        }
        guard logits.dataType == boxes.dataType,
              logits.dataType == .float16 || logits.dataType == .float32
        else { throw ModelError.malformed("logits and boxes are not both float16 or float32") }
        return image
    }

    func remove() async throws {
        guard !removing else { throw CancellationError() }
        removing = true
        defer { removing = false }
        model = nil
        constraint = nil
        revision = nil
        try await PanelDetector.shared.remove()
    }

    func find(in page: UIImage) async throws -> [[CGPoint]] {
        guard let image = page.cgImage else { throw TranslationError.notDrawable }

        let (model, constraint) = try await prepared()

        let feature = try MLFeatureValue(
            cgImage: image,
            constraint: constraint,
            options: [.cropAndScale: VNImageCropAndScaleOption.scaleFill.rawValue]
        )

        let output = try await model.prediction(
            from: try MLDictionaryFeatureProvider(dictionary: ["image": feature]))

        guard
            let logits = output.featureValue(for: "logits")?.multiArrayValue,
            let boxes = output.featureValue(for: "boxes")?.multiArrayValue,
            logits.shape.map(\.intValue) == [1, Detection.queries, Detection.classes],
            boxes.shape.map(\.intValue) == [1, Detection.queries, 4]
        else {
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
            throw TranslationError.undetectable
        }
        let kept = resolved(candidates)

        return ordered(kept).map {
            stroke(for: $0.box, rounded: $0.kind == Detection.bubble)
        }
    }

    private func prepared() async throws -> (MLModel, MLImageConstraint) {
        guard !removing else { throw CancellationError() }
        if let model, let constraint { return (model, constraint) }
        try await prepare()
        guard let model, let constraint else { throw TranslationError.undetectable }
        return (model, constraint)
    }

    private struct Candidate {
        let kind: Int
        let score: Double
        let box: CGRect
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
}
