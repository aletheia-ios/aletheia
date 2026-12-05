//
//  V3Pack.swift
//  Aletheia
//
//  Created by Angelo Carasig on 6/10/2026.
//

import CoreML
import CryptoKit
import Foundation
import ImageIO
import SentencepieceTokenizer
import os

actor V3Pack: RecommenderPack {
    static let contract = "aletheia.recommender/3"
    static let required = ["display.sqlite", "sentencepiece.bpe.model"]

    private let name: String
    private let locate: @Sendable () throws -> URL
    private let cache: @Sendable () throws -> URL

    private var loaded: Loaded?
    private var loading: Task<Loaded, Error>?
    private var verified = false

    private struct Loaded {
        let model: MLModel
        let constraint: MLImageConstraint
        let display: V3Display
        let tags: [String: V3Tag]
        let tokenizer: SentencepieceTokenizer
        let side: URL
        let files: [String: SideFile]
        let label: String
    }

    struct SideFile: Decodable, Sendable {
        let bytes: Int
        let sha256: String
    }

    struct Prediction: Sendable {
        let matched: Int32
        let ids: [Int32]
    }

    init(
        name: String,
        package locate: @escaping @Sendable () throws -> URL,
        cache: @escaping @Sendable () throws -> URL
    ) {
        self.name = name
        self.locate = locate
        self.cache = cache
    }

    init(option: RecommendationModelOption) {
        self.init(
            name: option.name, package: { try option.packageURL() },
            cache: { try option.directory() })
    }

    func prepare(verifying: Bool) async throws {
        let loaded = try await load()
        guard verifying, !verified else { return }
        try Self.verify(loaded.files, in: loaded.side)
        verified = true
    }

    static func verify(_ files: [String: SideFile], in side: URL) throws {
        for (name, file) in files {
            guard try ModelDownloader.sha256(of: side.appending(path: name)) == file.sha256 else {
                throw ModelError.sideFile(name: name, reason: "sha256 mismatch")
            }
        }
    }

    func recommend(_ seed: V3Seed, ceiling: Int32, limit: Int) async throws -> [Recommendation] {
        let loaded = try await load()
        let prediction = try await predict(seed, ceiling: ceiling)
        return try loaded.display.recommendations(for: Array(prediction.ids.prefix(limit)))
    }

    func predict(_ seed: V3Seed, ceiling: Int32) async throws -> Prediction {
        let loaded = try await load()
        let started = Date.now
        let inputs = try V3Inputs(
            seed, tags: loaded.tags, tokenizer: loaded.tokenizer,
            cover: seed.cover.flatMap(Self.image), ceiling: ceiling)
        let output = try await loaded.model.prediction(
            from: inputs.provider(imageConstraint: loaded.constraint))
        guard let ids = output.featureValue(for: "catalog_ids")?.multiArrayValue,
            let matched = output.featureValue(for: "matched_id")?.multiArrayValue
        else { throw ModelError.malformed("prediction has no catalog_ids or matched_id") }

        let prediction = Prediction(
            matched: matched[0].int32Value,
            ids: (0..<ids.count).map { ids[$0].int32Value }.filter { $0 >= 0 })
        let path = prediction.matched >= 0 ? "catalogue \(prediction.matched)" : "raw"
        AppLog.shared.log(
            "\(loaded.label) \(path) as \(seed.type.rawValue) in \(Int(Date.now.timeIntervalSince(started) * 1000))ms",
            level: .debug, category: .recommendations)
        return prediction
    }

    private func load() async throws -> Loaded {
        if let loaded { return loaded }
        if let loading { return try await loading.value }
        let task = Task { [name, locate, cache] in
            try await Self.open(name: name, package: locate(), cache: cache())
        }
        loading = task
        defer { loading = nil }
        let opened = try await task.value
        loaded = opened
        return opened
    }

    private static func open(name: String, package: URL, cache: URL) async throws -> Loaded {
        let started = Date.now
        let label = "\(name) \(package.deletingLastPathComponent().lastPathComponent)"
        AppLog.shared.log(
            "\(label) loading - \(Int64(os_proc_available_memory()).formatted(.byteCount(style: .memory))) free",
            category: .recommendations)
        let compiled = try await compiledModel(package, in: cache, label: label)
        let configuration = MLModelConfiguration()
        configuration.computeUnits = .cpuOnly
        let model: MLModel
        do {
            model = try await MLModel.load(contentsOf: compiled, configuration: configuration)
        } catch {
            throw ModelError.load(error)
        }

        let metadata =
            model.modelDescription.metadata[.creatorDefinedKey] as? [String: String] ?? [:]
        guard metadata["contract"] == contract else {
            throw ModelError.unsupportedContract(found: metadata["contract"])
        }
        guard
            let constraint = model.modelDescription.inputDescriptionsByName["image"]?
                .imageConstraint
        else { throw ModelError.malformed("no image input constraint") }

        let side = package.appending(path: "Data/aletheia")
        let files = try sideFiles(metadata["side_files"], in: side, required: required)

        let display = try V3Display(url: side.appending(path: "display.sqlite"))
        let tokenizer = try SentencepieceTokenizer(
            modelPath: side.appending(path: "sentencepiece.bpe.model").path(percentEncoded: false),
            tokenOffset: 0)
        AppLog.shared.log(
            "\(label) loaded in \(Int(Date.now.timeIntervalSince(started) * 1000))ms",
            category: .recommendations)

        return Loaded(
            model: model, constraint: constraint, display: display, tags: try display.tags(),
            tokenizer: tokenizer, side: side, files: files, label: label)
    }

    static func sideFiles(_ json: String?, in side: URL, required: [String]) throws -> [String:
        SideFile]
    {
        guard let data = json?.data(using: .utf8) else {
            throw ModelError.malformed("no side_files in the model metadata")
        }
        let files: [String: SideFile]
        do {
            files = try JSONDecoder().decode([String: SideFile].self, from: data)
        } catch {
            throw ModelError.malformed("side_files is not valid json - \(error)")
        }
        for name in required where files[name] == nil {
            throw ModelError.sideFile(name: name, reason: "not declared in side_files")
        }
        for (name, file) in files {
            let size = try? side.appending(path: name).resourceValues(forKeys: [.fileSizeKey])
                .fileSize
            guard let size else {
                throw ModelError.sideFile(name: name, reason: "missing")
            }
            guard size == file.bytes else {
                throw ModelError.sideFile(
                    name: name, reason: "expected \(file.bytes) bytes, found \(size)")
            }
        }
        return files
    }

    static func compiledModel(_ package: URL, in directory: URL, label: String) async throws
        -> URL
    {
        let parts = [
            "Manifest.json", "Data/com.apple.CoreML/model.mlmodel",
            "Data/com.apple.CoreML/weights/weight.bin",
        ]
        let stamp = try parts.map { part in
            let values = try package.appending(path: part)
                .resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
            return
                "\(values.fileSize ?? 0)-\(values.contentModificationDate?.timeIntervalSince1970 ?? 0)"
        }
        let revision = SHA256.hash(data: Data(stamp.joined(separator: ",").utf8))
            .prefix(8).map { String(format: "%02x", $0) }.joined()
        let destination = directory.appending(path: "\(revision).mlmodelc")
        if FileManager.default.fileExists(atPath: destination.path(percentEncoded: false)) {
            return destination
        }

        let started = Date.now
        let compiled: URL
        do {
            compiled = try await MLModel.compileModel(at: package)
        } catch {
            throw ModelError.compile(error)
        }
        let staging = directory.appending(path: ".\(UUID().uuidString).mlmodelc")
        defer {
            try? FileManager.default.removeItem(at: compiled)
            try? FileManager.default.removeItem(at: staging)
        }
        try FileManager.default.copyItem(at: compiled, to: staging)
        do {
            try shareWeights(from: package, into: staging)
        } catch {
            AppLog.shared.log(
                "\(label) weights not shared, keeping the compiled copy - \(AppLog.describe(error))",
                level: .warning, category: .recommendations)
        }
        try FileManager.default.moveItem(at: staging, to: destination)
        for entry in try FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: nil)
        where entry.lastPathComponent != destination.lastPathComponent
            && entry.pathExtension == "mlmodelc"
        {
            try? FileManager.default.removeItem(at: entry)
        }
        AppLog.shared.log(
            "\(label) compiled in \(Int(Date.now.timeIntervalSince(started) * 1000))ms",
            category: .recommendations)
        return destination
    }

    static func shareWeights(from package: URL, into compiled: URL) throws {
        let source = package.appending(path: "Data/com.apple.CoreML/weights/weight.bin")
        let target = compiled.appending(path: "weights/weight.bin")
        let sizes = try [source, target].map {
            try $0.resourceValues(forKeys: [.fileSizeKey]).fileSize
        }
        guard sizes[0] == sizes[1],
            try ModelDownloader.sha256(of: source) == ModelDownloader.sha256(of: target)
        else { return }
        let clone = target.deletingLastPathComponent().appending(path: ".weight.bin.clone")
        try? FileManager.default.removeItem(at: clone)
        try FileManager.default.copyItem(at: source, to: clone)
        _ = try FileManager.default.replaceItemAt(target, withItemAt: clone)
    }

    static func image(_ url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }
}
