//
//  AssetStoring.swift
//  Aletheia
//
//  Created by Angelo Carasig on 6/8/2026.
//

import Foundation

struct Asset: Sendable {
    let key: String
    let parts: [URL]
    let folder: URL

    let headers: [String: String]

    var collected: Bool { parts.count > 1 }
}

extension Asset {
    static func shardedPath(key: String, folder: URL) -> URL {
        let digest = Checksum.hex(key)
        return
            folder
            .appending(path: String(digest.prefix(2)))
            .appending(path: digest)
    }

    var location: URL {
        Self.shardedPath(key: key, folder: folder)
    }

    func part(_ index: Int) -> URL {
        collected ? location.appending(path: String(format: "%04d", index)) : location
    }

    var directory: URL {
        collected ? location : location.deletingLastPathComponent()
    }
}

protocol AssetStoring: Sendable {
    func store(_ asset: Asset, progress: (@Sendable (Int, Int) -> Void)?) async throws -> String
    func storeLocal(_ data: Data, key: String, folder: URL) throws -> String
    func resolve(_ relative: String?) -> URL?
    func sweep(_ folder: URL, keeping live: Set<String>) throws -> Int
}

extension AssetStoring {
    func store(_ asset: Asset) async throws -> String {
        try await store(asset, progress: nil)
    }
}

enum AssetError: DescribableError {
    case notAnImage(URL)

    var errorDescription: String? { "Couldn't Save Image" }
    var failureReason: String? { "The file that came back wasn't an image." }

    var isRetryable: Bool { false }
}
