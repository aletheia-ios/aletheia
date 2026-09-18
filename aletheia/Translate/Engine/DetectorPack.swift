//
//  DetectorPack.swift
//  aletheia
//
//  Created by Angelo Carasig on 4/9/2026.
//

import BackgroundAssets
import CoreML
import CryptoKit
import Foundation
import System

actor DetectorPack {
    static let shared = DetectorPack()
    static let id = "bubble-detector-v1"
    static let root = "bubble-detector-v1"

    private static let model = "BubbleDetector.mlpackage"
    private var compiling: Task<URL, Error>?
    private var removing = false
    private var memo: (stamp: [String], url: URL)?

    static var isSupported: Bool { AssetPacks.isSupported }

    static func status() async -> AssetPack.Status? {
        guard isSupported else { return nil }
        return try? await AssetPackManager.shared.status(ofAssetPackWithID: id)
    }

    static func download() async throws {
        guard isSupported else { throw AssetPacks.Unsupported() }
        let pack = try await AssetPackManager.shared.assetPack(withID: id)
        try await AssetPackManager.shared.ensureLocalAvailability(of: pack)
    }

    func remove() async throws {
        guard Self.isSupported else { throw AssetPacks.Unsupported() }
        guard !removing else { throw CancellationError() }
        removing = true
        defer { removing = false }
        if let compiling { _ = await compiling.result }
        memo = nil
        try FileManager.default.removeItem(at: cacheDirectory())
        try await AssetPackManager.shared.remove(assetPackWithID: Self.id)
    }

    func compiled() async throws -> URL {
        guard Self.isSupported else { throw AssetPacks.Unsupported() }
        guard !removing else { throw CancellationError() }
        if let compiling { return try await compiling.value }
        let task = Task {
            let source = try AssetPackManager.shared.url(for: FilePath("\(Self.root)/\(Self.model)"))
            let directory = try cacheDirectory()
            let files = ["Manifest.json", "Data/com.apple.CoreML/model.mlmodel",
                         "Data/com.apple.CoreML/weights/weight.bin"].map { source.appending(path: $0) }
            let stamp = try files.map { file in
                let values = try file.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
                return "\(values.fileSize ?? 0)-\(values.contentModificationDate?.timeIntervalSince1970 ?? 0)"
            }
            if let memo, memo.stamp == stamp, FileManager.default.fileExists(atPath: memo.url.path) {
                return memo.url
            }
            var hash = SHA256()
            for file in files {
                hash.update(data: try Data(contentsOf: file, options: .mappedIfSafe))
            }
            let revision = hash.finalize().map { String(format: "%02x", $0) }.joined()
            let destination = directory.appending(path: "\(revision).mlmodelc")
            if FileManager.default.fileExists(atPath: destination.path) {
                memo = (stamp, destination)
                return destination
            }
            let compiled = try await MLModel.compileModel(at: source)
            let staging = directory.appending(path: ".\(UUID().uuidString).mlmodelc")
            defer {
                try? FileManager.default.removeItem(at: compiled)
                try? FileManager.default.removeItem(at: staging)
            }
            try FileManager.default.copyItem(at: compiled, to: staging)
            try FileManager.default.moveItem(at: staging, to: destination)
            for entry in try FileManager.default.contentsOfDirectory(
                at: directory, includingPropertiesForKeys: nil)
            where entry != destination && entry.pathExtension == "mlmodelc" {
                try? FileManager.default.removeItem(at: entry)
            }
            memo = (stamp, destination)
            return destination
        }
        compiling = task
        defer { compiling = nil }
        return try await task.value
    }

    private func cacheDirectory() throws -> URL {
        let base = try FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask,
            appropriateFor: nil, create: true)

        var directory = base.appending(path: "BubbleDetector", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(
            at: directory, withIntermediateDirectories: true)

        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try directory.setResourceValues(values)
        return directory
    }
}
