//
//  OrihimeModelCache.swift
//  aletheia
//
//  Created by Angelo Carasig on 21/8/2026.
//

import CoreML
import Foundation

enum OrihimeModelCache {
    static func compiledModel(
        named name: String, packId: String, builtAt: String, sourceURL: URL
    ) async throws -> URL {
        let directory = try cacheDirectory()
        let key = sanitized("\(packId)-\(builtAt)-\(name)")
        let destination = directory.appending(path: "\(key).mlmodelc")

        if FileManager.default.fileExists(atPath: destination.path) {
            return destination
        }

        try? removeStaleCompiledModels(for: name, packId: packId, in: directory, keeping: key)

        let compiled = try await MLModel.compileModel(at: sourceURL)
        try FileManager.default.copyItem(at: compiled, to: destination)
        return destination
    }

    private static func removeStaleCompiledModels(
        for name: String, packId: String, in directory: URL, keeping key: String
    ) throws {
        let prefix = sanitized("\(packId)-")
        let suffix = sanitized("-\(name)")
        let entries = try FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: nil)
        for entry in entries {
            let stem = entry.deletingPathExtension().lastPathComponent
            guard stem != key, stem.hasPrefix(prefix), stem.hasSuffix(suffix) else { continue }
            try? FileManager.default.removeItem(at: entry)
        }
    }

    private static func cacheDirectory() throws -> URL {
        let base = try FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask,
            appropriateFor: nil, create: true)
        let directory = base.appending(path: "OrihimeModels", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(
            at: directory, withIntermediateDirectories: true)
        return directory
    }

    private static func sanitized(_ value: String) -> String {
        value.replacingOccurrences(of: "[^A-Za-z0-9._-]", with: "-", options: .regularExpression)
    }
}
