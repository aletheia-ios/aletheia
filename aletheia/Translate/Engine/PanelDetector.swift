//
//  PanelDetector.swift
//  aletheia
//
//  Created by Angelo Carasig on 4/9/2026.
//

import CoreML
import CryptoKit
import Foundation

actor PanelDetector {
    static let shared = PanelDetector()
    static let model = Model()

    struct Model: DownloadableModel {
        let manifest = URL(string: "https://assets.aletheia.moe/models/panel-detector/manifest.json")!
        let package = "panel-detector.mlpackage"
        let contract = "aletheia.panel-detector/1"
        let folder = "PanelDetector"
    }

    private var compiling: Task<URL, Error>?
    private var removing = false
    private var memo: (stamp: [String], url: URL)?

    func remove() async throws {
        guard !removing else { throw CancellationError() }
        removing = true
        defer { removing = false }
        if let compiling { _ = await compiling.result }
        memo = nil
        try FileManager.default.removeItem(at: Self.model.directory())
    }

    func compiled() async throws -> URL {
        guard !removing else { throw CancellationError() }
        if let compiling { return try await compiling.value }
        let task = Task {
            let source = try Self.model.packageURL()
            let directory = try Self.model.directory()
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
            let started = Date.now
            let compiled: URL
            do {
                compiled = try await MLModel.compileModel(at: source)
            } catch {
                throw ModelError.compile(error)
            }
            let staging = directory.appending(path: ".\(UUID().uuidString).mlmodelc")
            defer {
                try? FileManager.default.removeItem(at: compiled)
                try? FileManager.default.removeItem(at: staging)
            }
            try FileManager.default.copyItem(at: compiled, to: staging)
            try FileManager.default.moveItem(at: staging, to: destination)
            for entry in try FileManager.default.contentsOfDirectory(
                at: directory, includingPropertiesForKeys: nil)
            where entry.lastPathComponent != destination.lastPathComponent
                && entry.pathExtension == "mlmodelc"
            {
                try? FileManager.default.removeItem(at: entry)
            }
            let version = source.deletingLastPathComponent().lastPathComponent
            AppLog.shared.log(
                "panel detector \(version) compiled in \(Int(Date.now.timeIntervalSince(started) * 1000))ms",
                category: .translate)
            memo = (stamp, destination)
            return destination
        }
        compiling = task
        defer { compiling = nil }
        return try await task.value
    }
}
