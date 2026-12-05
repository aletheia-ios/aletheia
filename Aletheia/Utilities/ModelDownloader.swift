//
//  ModelDownloader.swift
//  Aletheia
//
//  Created by Angelo Carasig on 6/10/2026.
//

import CryptoKit
import Foundation
import os

protocol DownloadableModel: Sendable {
    var manifest: URL { get }
    var package: String { get }
    var contract: String { get }
    var folder: String { get }
}

extension DownloadableModel {
    func packageURL() throws -> URL {
        guard let installed = ModelDownloader.installed(self) else { throw ModelError.unavailable }
        return installed.package
    }

    func directory() throws -> URL {
        let base = try FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask,
            appropriateFor: nil, create: true)
        var directory = base.appending(path: folder, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try directory.setResourceValues(values)
        return directory
    }
}

struct ModelDownloader: Sendable {
    let network: NetworkConfiguration
    var available: @Sendable (URL) -> Int64? = Self.availableCapacity

    private static let hashChunk = 4 << 20

    private static let progressSteps: Int64 = 200

    struct Manifest: Decodable, Sendable, Equatable {
        let version: String
        let base: URL
        let files: [File]
        let contract: String?

        struct File: Decodable, Sendable, Equatable {
            let path: String
            let bytes: Int64
            let sha256: String
        }

        var bytes: Int64 { files.reduce(0) { $0 + $1.bytes } }
    }

    func manifest(for model: some DownloadableModel) async throws -> Manifest {
        let manifest: Manifest = try await network.get(url: model.manifest)
        for file in manifest.files
        where file.path.hasPrefix("/") || file.path.split(separator: "/").contains("..") {
            throw ModelError.malformed("manifest path \(file.path) leaves the package")
        }
        if let contract = manifest.contract, contract != model.contract {
            throw ModelError.unsupportedContract(found: contract)
        }
        return manifest
    }

    static func installed(_ model: some DownloadableModel) -> (version: String, package: URL)? {
        guard let packages = try? packages(model),
            let entries = try? FileManager.default.contentsOfDirectory(
                at: packages, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
        else { return nil }
        for entry in entries {
            let package = entry.appending(path: model.package)
            if FileManager.default.fileExists(atPath: package.path(percentEncoded: false)) {
                return (entry.lastPathComponent, package)
            }
        }
        return nil
    }

    func download(
        _ model: some DownloadableModel,
        _ manifest: Manifest,
        progress: @escaping @Sendable (Int64) -> Void
    ) async throws -> URL {
        let packages = try Self.packages(model)
        let staging = packages.appending(path: ".\(manifest.version)", directoryHint: .isDirectory)
        let root = staging.appending(path: model.package, directoryHint: .isDirectory)

        let needed = Self.spaceNeeded(manifest, in: root)
        if let free = available(packages), free < needed {
            throw ModelError.notEnoughSpace(needed: needed, free: free)
        }

        var done: Int64 = 0
        for file in manifest.files {
            try Task.checkCancellation()
            let name = URL(filePath: file.path).lastPathComponent
            let target = root.appending(path: file.path)
            try FileManager.default.createDirectory(
                at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            if Self.size(of: target) > file.bytes { try FileManager.default.removeItem(at: target) }

            if Self.size(of: target) != file.bytes {
                let before = done
                do {
                    try await network.download(
                        url: manifest.base.appending(path: file.path), to: target
                    ) { written in progress(before + written) }
                } catch  where !Failure.isCancellation(error) {
                    throw ModelError.download(
                        file: name, done: before + Self.size(of: target), total: manifest.bytes,
                        underlying: error)
                }
            }

            let size = Self.size(of: target)
            guard size == file.bytes else {
                try? FileManager.default.removeItem(at: target)
                throw ModelError.sideFile(
                    name: name, reason: "expected \(file.bytes) bytes, got \(size)")
            }
            guard try Self.sha256(of: target) == file.sha256 else {
                try? FileManager.default.removeItem(at: target)
                throw ModelError.sideFile(name: name, reason: "sha256 mismatch")
            }
            done += file.bytes
            progress(done)
        }

        try Task.checkCancellation()
        let destination = packages.appending(path: manifest.version, directoryHint: .isDirectory)
        try? FileManager.default.removeItem(at: destination)
        try FileManager.default.moveItem(at: staging, to: destination)
        for entry in try FileManager.default.contentsOfDirectory(
            at: packages, includingPropertiesForKeys: nil)
        where entry.lastPathComponent != destination.lastPathComponent {
            try? FileManager.default.removeItem(at: entry)
        }
        return destination.appending(path: model.package)
    }

    static func discardStaged(_ model: some DownloadableModel) {
        guard let packages = try? packages(model),
            let entries = try? FileManager.default.contentsOfDirectory(
                at: packages, includingPropertiesForKeys: nil)
        else { return }

        for entry in entries where entry.lastPathComponent.hasPrefix(".") {
            try? FileManager.default.removeItem(at: entry)
        }
    }

    static func throttled(total: Int64, _ publish: @escaping @Sendable (Int64) -> Void)
        -> @Sendable (Int64) -> Void
    {
        let step = max(total / progressSteps, 1)
        let reported = OSAllocatedUnfairLock(initialState: Int64(0))
        return { done in
            let due = reported.withLock { last in
                guard abs(done - last) >= step || done == total else { return false }
                last = done
                return true
            }
            if due { publish(done) }
        }
    }

    static func spaceNeeded(_ manifest: Manifest, in root: URL) -> Int64 {
        remaining(manifest, in: root) + (manifest.files.map(\.bytes).max() ?? 0)
    }

    static func summary(_ model: some DownloadableModel, _ manifest: Manifest) -> String {
        let size = manifest.bytes.formatted(.byteCount(style: .file))
        let staged = staged(model, manifest)
        let resumed =
            staged > 0 ? ", \(staged.formatted(.byteCount(style: .file))) already on device" : ""
        return "\(manifest.files.count) files, \(size)\(resumed)"
    }

    static func elapsed(since start: ContinuousClock.Instant) -> String {
        (ContinuousClock.now - start).formatted(
            .units(allowed: [.hours, .minutes, .seconds], width: .narrow))
    }

    private static func staged(_ model: some DownloadableModel, _ manifest: Manifest) -> Int64 {
        guard let packages = try? packages(model) else { return 0 }
        let root = packages.appending(
            path: ".\(manifest.version)/\(model.package)", directoryHint: .isDirectory)
        return manifest.bytes - remaining(manifest, in: root)
    }

    private static func remaining(_ manifest: Manifest, in root: URL) -> Int64 {
        manifest.files.reduce(Int64(0)) { total, file in
            total + max(file.bytes - size(of: root.appending(path: file.path)), 0)
        }
    }

    static func availableCapacity(_ url: URL) -> Int64? {
        try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
            .volumeAvailableCapacityForImportantUsage
    }

    static func sha256(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hash = SHA256()
        while let chunk = try handle.read(upToCount: hashChunk), !chunk.isEmpty {
            hash.update(data: chunk)
        }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private static func packages(_ model: some DownloadableModel) throws -> URL {
        let packages = try model.directory().appending(
            path: "packages", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: packages, withIntermediateDirectories: true)
        return packages
    }

    private static func size(of url: URL) -> Int64 {
        let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize
        return Int64(size ?? 0)
    }
}
