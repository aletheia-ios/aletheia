//
//  ZipArchive.swift
//  aletheia
//
//  Created by Angelo Carasig on 5/9/2026.
//

import Foundation
import ZIPFoundation

enum ZipArchive {
    enum Failure: DescribableError {
        case notAZip
        case unsafePath(String)
        case tooLarge
        case corrupt

        var errorDescription: String? { "Source Download Is Damaged" }

        var failureReason: String? {
            switch self {
            case .notAZip: "It isn't a zip archive."
            case .unsafePath(let name): "It contains an unsafe path: \(name)"
            case .tooLarge: "It's larger than a source should be."
            case .corrupt: "It couldn't be read."
            }
        }

        var isRetryable: Bool { false }
    }

    private enum Limit {
        static let entry: UInt64 = 64 * 1024 * 1024
        static let total: UInt64 = 128 * 1024 * 1024
        static let entries = 64
    }

    static func extract(_ archive: URL, into directory: URL) throws {
        let zip: Archive
        do {
            zip = try Archive(url: archive, accessMode: .read)
        } catch {
            throw Failure.notAZip
        }

        var total: UInt64 = 0
        var count = 0

        for entry in zip {
            guard entry.type == .file else { continue }

            let name = entry.path
            guard !name.contains(".."), !name.hasPrefix("/"), !name.contains("/"),
                !name.isEmpty
            else { throw Failure.unsafePath(name) }

            count += 1
            total += entry.uncompressedSize
            guard entry.uncompressedSize <= Limit.entry, total <= Limit.total,
                count <= Limit.entries
            else { throw Failure.tooLarge }
        }

        guard count > 0 else { throw Failure.notAZip }

        for entry in zip where entry.type == .file {
            let destination = directory.appendingPathComponent(entry.path)
            do {
                _ = try zip.extract(entry, to: destination)
            } catch {
                AppLog.shared.log(
                    "source archive entry unreadable - \(entry.path), \(error)", level: .debug,
                    category: .sources)
                throw Failure.corrupt
            }
        }
    }
}
