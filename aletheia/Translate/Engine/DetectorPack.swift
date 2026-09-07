//
//  DetectorPack.swift
//  aletheia
//
//  Created by Angelo Carasig on 4/9/2026.
//

import BackgroundAssets
import CoreML
import Foundation
import System

enum DetectorPack {
    static let id = "bubble-detector-v1"

    static let root = "bubble-detector-v1-2026.09"

    private static let model = "BubbleDetector.mlpackage"

    static var isSupported: Bool { AssetPacks.isSupported }

    static func status() async -> AssetPack.Status? {
        guard isSupported else { return nil }
        return try? await AssetPackManager.shared.status(ofAssetPackWithID: id)
    }

    static func isDownloaded() async -> Bool {
        await status()?.contains(.downloaded) ?? false
    }

    static func download() async throws {
        guard isSupported else { throw AssetPacks.Unsupported() }
        let pack = try await AssetPackManager.shared.assetPack(withID: id)
        try await AssetPackManager.shared.ensureLocalAvailability(of: pack)
    }

    static func remove() async throws {
        guard isSupported else { throw AssetPacks.Unsupported() }
        try await AssetPackManager.shared.remove(assetPackWithID: id)
    }


    static func compiled() async throws -> URL {
        let directory = try cacheDirectory()
        let destination = directory.appending(path: "\(id).mlmodelc")

        if FileManager.default.fileExists(atPath: destination.path) {
            return destination
        }

        try? evictStale(keeping: destination.lastPathComponent, in: directory)

        guard isSupported else { throw AssetPacks.Unsupported() }
        let source = try AssetPackManager.shared.url(for: FilePath("\(root)/\(model)"))
        let compiled = try await MLModel.compileModel(at: source)
        try FileManager.default.copyItem(at: compiled, to: destination)

        return destination
    }

    private static func evictStale(keeping name: String, in directory: URL) throws {
        let entries = try FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: nil)

        for entry in entries where entry.lastPathComponent != name {
            guard entry.pathExtension == "mlmodelc" else { continue }
            try? FileManager.default.removeItem(at: entry)
        }
    }

    private static func cacheDirectory() throws -> URL {
        let base = try FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask,
            appropriateFor: nil, create: true)

        let directory = base.appending(path: "BubbleDetector", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(
            at: directory, withIntermediateDirectories: true)

        return directory
    }
}
