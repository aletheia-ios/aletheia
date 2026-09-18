//
//  OrihimeCoverEncoder.swift
//  aletheia
//
//  Created by Angelo Carasig on 21/8/2026.
//

import CoreML
import CoreGraphics
import Foundation
import Vision

actor OrihimeCoverEncoder {
    private var model: MLModel?
    private var constraint: MLImageConstraint?
    private var failure: RecommenderError?

    private static let computeUnits: MLComputeUnits = .cpuAndNeuralEngine

    func prepare(bundle: OrihimeBundle) async throws {
        guard model == nil else { return }
        if let failure { throw failure }
        do {
            let packageURL = try bundle.modelURL("models/cover-mobileclip-s0.mlpackage")
            let compiledURL = try await OrihimeModelCache.shared.compiledModel(
                named: "cover-mobileclip-s0",
                packId: bundle.packId,
                builtAt: bundle.manifest.builtAt,
                sourceURL: packageURL)
            let configuration = MLModelConfiguration()
            configuration.computeUnits = Self.computeUnits
            let loaded = try MLModel(contentsOf: compiledURL, configuration: configuration)
            guard let imageConstraint = loaded.modelDescription.inputDescriptionsByName["image"]?
                .imageConstraint
            else {
                throw RecommenderError.malformed(
                    file: "cover-mobileclip-s0", reason: "no image input constraint")
            }
            model = loaded
            constraint = imageConstraint
        } catch let error as RecommenderError {
            failure = error
            throw error
        } catch {
            let wrapped = RecommenderError.malformed(
                file: "cover-mobileclip-s0", reason: String(describing: error))
            failure = wrapped
            throw wrapped
        }
    }

    func encode(_ image: CGImage) throws -> [Float] {
        guard let model, let constraint else { throw RecommenderError.unavailable }
        let options: [MLFeatureValue.ImageOption: Any] = [
            .cropAndScale: VNImageCropAndScaleOption.centerCrop.rawValue
        ]
        let feature = try MLFeatureValue(cgImage: image, constraint: constraint, options: options)
        let input = try MLDictionaryFeatureProvider(dictionary: ["image": feature])
        let output = try model.prediction(from: input)
        guard let embedding = output.featureValue(for: "final_emb_1")?.multiArrayValue else {
            throw RecommenderError.malformed(
                file: "cover-mobileclip-s0", reason: "no final_emb_1 output")
        }
        return (0..<embedding.count).map { Float(truncating: embedding[$0]) }
    }
}
