//
//  ModelDownloader.swift
//  aletheia
//
//  Created by Angelo Carasig on 6/10/2026.
//

import CryptoKit
import Foundation

struct ModelDownloader: Sendable {
    let network: NetworkConfiguration
    var available: @Sendable (URL) -> Int64? = Self.availableCapacity

    private static let hashChunk = 4 << 20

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

    func manifest(for option: RecommendationModelOption) async throws -> Manifest {
        let manifest: Manifest = try await network.get(url: option.manifest)
        for file in manifest.files
        where file.path.hasPrefix("/") || file.path.split(separator: "/").contains("..") {
            throw RecommenderError.malformed("manifest path \(file.path) leaves the package")
        }
        if let contract = manifest.contract, contract != V3Pack.contract {
            throw RecommenderError.unsupportedContract(found: contract)
        }
        return manifest
    }

    static func installed(_ option: RecommendationModelOption) -> (version: String, package: URL)? {
        guard let packages = try? packages(option),
            let entries = try? FileManager.default.contentsOfDirectory(
                at: packages, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
        else { return nil }
        for entry in entries {
            let package = entry.appending(path: option.package)
            if FileManager.default.fileExists(atPath: package.path(percentEncoded: false)) {
                return (entry.lastPathComponent, package)
            }
        }
        return nil
    }

    func download(
        _ option: RecommendationModelOption,
        _ manifest: Manifest,
        progress: @escaping @Sendable (Int64) -> Void
    ) async throws -> URL {
        let packages = try Self.packages(option)
        let staging = packages.appending(path: ".\(manifest.version)", directoryHint: .isDirectory)
        let root = staging.appending(path: option.package, directoryHint: .isDirectory)

        let needed = Self.spaceNeeded(manifest, in: root)
        if let free = available(packages), free < needed {
            throw RecommenderError.notEnoughSpace(needed: needed)
        }

        var done: Int64 = 0
        for file in manifest.files {
            try Task.checkCancellation()
            let target = root.appending(path: file.path)
            try FileManager.default.createDirectory(
                at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            if Self.size(of: target) > file.bytes { try FileManager.default.removeItem(at: target) }

            if Self.size(of: target) != file.bytes {
                let before = done
                try await network.download(
                    url: manifest.base.appending(path: file.path), to: target
                ) { written in progress(before + written) }
            }

            let size = Self.size(of: target)
            guard size == file.bytes else {
                try? FileManager.default.removeItem(at: target)
                throw RecommenderError.sideFile(
                    name: file.path, reason: "expected \(file.bytes) bytes, got \(size)")
            }
            let digest = try Self.sha256(of: target)
            guard digest == file.sha256 else {
                try? FileManager.default.removeItem(at: target)
                throw RecommenderError.sideFile(name: file.path, reason: "sha256 \(digest)")
            }
            done += file.bytes
            progress(done)
        }

        let destination = packages.appending(path: manifest.version, directoryHint: .isDirectory)
        try? FileManager.default.removeItem(at: destination)
        try FileManager.default.moveItem(at: staging, to: destination)
        for entry in try FileManager.default.contentsOfDirectory(
            at: packages, includingPropertiesForKeys: nil)
        where entry.lastPathComponent != destination.lastPathComponent {
            try? FileManager.default.removeItem(at: entry)
        }
        return destination.appending(path: option.package)
    }

    static func spaceNeeded(_ manifest: Manifest, in root: URL) -> Int64 {
        let remaining = manifest.files.reduce(Int64(0)) { total, file in
            total + max(file.bytes - size(of: root.appending(path: file.path)), 0)
        }
        return remaining + (manifest.files.map(\.bytes).max() ?? 0)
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

    private static func packages(_ option: RecommendationModelOption) throws -> URL {
        let packages = try option.directory().appending(path: "packages", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: packages, withIntermediateDirectories: true)
        return packages
    }

    private static func size(of url: URL) -> Int64 {
        let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize
        return Int64(size ?? 0)
    }
}
