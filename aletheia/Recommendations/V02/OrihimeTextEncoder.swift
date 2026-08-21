//
//  OrihimeTextEncoder.swift
//  aletheia
//
//  Created by Angelo Carasig on 21/8/2026.
//

import CoreML
import Foundation
import SentencepieceTokenizer

actor OrihimeTextEncoder {
    private static let sequenceLength = 512
    private static let computeUnits: MLComputeUnits = .cpuAndNeuralEngine

    private var model: MLModel?
    private var tokenizer: SentencepieceTokenizer?
    private var failure: RecommenderError?

    func prepare(bundle: OrihimeBundle) async throws {
        guard model == nil else { return }
        if let failure { throw failure }
        do {
            let packageURL = try bundle.modelURL("models/text-e5-small.mlpackage")
            let compiledURL = try await OrihimeModelCache.compiledModel(
                named: "text-e5-small",
                packId: bundle.packId,
                builtAt: bundle.manifest.builtAt,
                sourceURL: packageURL)
            let configuration = MLModelConfiguration()
            configuration.computeUnits = Self.computeUnits
            model = try MLModel(contentsOf: compiledURL, configuration: configuration)

            let tokenizerURL = try bundle.modelURL(
                "models/text-tokenizer/sentencepiece.bpe.model")
            tokenizer = try SentencepieceTokenizer(modelPath: tokenizerURL.path)
        } catch let error as RecommenderError {
            failure = error
            throw error
        } catch {
            let wrapped = RecommenderError.malformed(
                file: "text-e5-small", reason: String(describing: error))
            failure = wrapped
            throw wrapped
        }
    }

    func encode(_ text: String) throws -> [Float] {
        guard let model, let tokenizer else { throw RecommenderError.unavailable }
        let (inputIds, attentionMask) = try tokenize(text, with: tokenizer)

        let input = try MLDictionaryFeatureProvider(dictionary: [
            "input_ids": MLFeatureValue(multiArray: inputIds),
            "attention_mask": MLFeatureValue(multiArray: attentionMask),
        ])
        let output = try model.prediction(from: input)
        guard let embedding = output.featureValue(for: "embedding")?.multiArrayValue else {
            throw RecommenderError.malformed(file: "text-e5-small", reason: "no embedding output")
        }
        return (0..<embedding.count).map { Float(truncating: embedding[$0]) }
    }

    private func tokenize(
        _ text: String, with tokenizer: SentencepieceTokenizer
    ) throws -> (MLMultiArray, MLMultiArray) {
        let pieces = try tokenizer.encode("query: " + text)
        let budget = Self.sequenceLength - 2
        let truncated = pieces.count > budget ? Array(pieces.prefix(budget)) : pieces

        var ids = [tokenizer.bosTokenId] + truncated + [tokenizer.eosTokenId]
        var mask = [Int](repeating: 1, count: ids.count)
        let padCount = Self.sequenceLength - ids.count
        if padCount > 0 {
            ids.append(contentsOf: repeatElement(tokenizer.padTokenId, count: padCount))
            mask.append(contentsOf: repeatElement(0, count: padCount))
        }

        let inputIds = try MLMultiArray(
            shape: [1, NSNumber(value: Self.sequenceLength)], dataType: .int32)
        let attentionMask = try MLMultiArray(
            shape: [1, NSNumber(value: Self.sequenceLength)], dataType: .int32)
        for i in 0..<Self.sequenceLength {
            inputIds[i] = NSNumber(value: ids[i])
            attentionMask[i] = NSNumber(value: mask[i])
        }
        return (inputIds, attentionMask)
    }
}
