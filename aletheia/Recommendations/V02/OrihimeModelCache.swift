//
//  OrihimeModelCache.swift
//  aletheia
//
//  Created by Angelo Carasig on 21/8/2026.
//

import CoreML
import Foundation

actor OrihimeModelCache {
    static let shared = OrihimeModelCache()

    private var compiling: [String: Task<URL, Error>] = [:]
    private var removing: Set<String> = []

    func compiledModel(
        named name: String, packId: String, builtAt: String, sourceURL: URL
    ) async throws -> URL {
        guard !removing.contains(packId) else { throw CancellationError() }
        let directory = try cacheDirectory()
        let key = sanitized("\(packId)-\(builtAt)-\(name)")
        let destination = directory.appending(path: "\(key).mlmodelc")

        if let task = compiling[key] { return try await task.value }
        if FileManager.default.fileExists(atPath: destination.path) {
            return destination
        }

        let task = Task {
            let compiled = try await MLModel.compileModel(at: sourceURL)
            let tmp = directory.appending(path: ".\(UUID().uuidString).mlmodelc")
            defer {
                try? FileManager.default.removeItem(at: tmp)
                try? FileManager.default.removeItem(at: compiled)
            }
            try FileManager.default.copyItem(at: compiled, to: tmp)
            try FileManager.default.moveItem(at: tmp, to: destination)
            do {
                try removeStaleCompiledModels(
                    for: name, packId: packId, in: directory, keeping: key)
            } catch {
                AppLog.shared.log(
                    "stale model cleanup failed: \(error)",
                    level: .error, category: .recommendations)
            }
            return destination
        }
        compiling[key] = task
        defer { compiling[key] = nil }
        return try await task.value
    }

    func remove(packId: String) async throws {
        guard removing.insert(packId).inserted else { throw CancellationError() }
        defer { removing.remove(packId) }
        let prefix = sanitized("\(packId)-")
        let pending = compiling.filter { $0.key.hasPrefix(prefix) }.map(\.value)
        for task in pending { _ = await task.result }
        let directory = try cacheDirectory()
        let entries = try FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: nil)
        for entry in entries where entry.lastPathComponent.hasPrefix(prefix)
            && entry.pathExtension == "mlmodelc"
        {
            try FileManager.default.removeItem(at: entry)
        }
    }

    private func removeStaleCompiledModels(
        for name: String, packId: String, in directory: URL, keeping key: String
    ) throws {
        let prefix = sanitized("\(packId)-")
        let suffix = sanitized("-\(name)")
        let entries = try FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: nil)
        for entry in entries {
            let stem = entry.deletingPathExtension().lastPathComponent
            guard stem != key, stem.hasPrefix(prefix), stem.hasSuffix(suffix) else { continue }
            try FileManager.default.removeItem(at: entry)
        }
    }

    private func cacheDirectory() throws -> URL {
        let base = try FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask,
            appropriateFor: nil, create: true)
        var directory = base.appending(path: "OrihimeModels", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(
            at: directory, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try directory.setResourceValues(values)
        return directory
    }

    private func sanitized(_ value: String) -> String {
        value.replacingOccurrences(of: "[^A-Za-z0-9._-]", with: "-", options: .regularExpression)
    }
}
