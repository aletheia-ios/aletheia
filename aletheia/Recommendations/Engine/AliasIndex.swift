//
//  AliasIndex.swift
//  aletheia
//
//  Created by Angelo Carasig on 14/8/2026.
//

import Foundation

struct AliasIndex: Sendable {
    private let hashes: MappedArray<UInt64>
    private let rows: MappedArray<UInt32>

    init(bundle: ModelBundle) throws {
        hashes = try bundle.array("aliases.bin", "hash", of: UInt64.self)
        rows = try bundle.array("aliases.bin", "row", of: UInt32.self)
        guard hashes.count == rows.count else {
            throw RecommenderError.malformed(file: "aliases.bin",
                                             reason: "hash and row arrays disagree")
        }
    }

    func tally(for names: [String]) -> [Int: Int] {
        var votes: [Int: Int] = [:]
        for name in names {
            for row in Set(candidates(for: name)) {
                votes[row, default: 0] += 1
            }
        }
        return votes
    }

    func candidates(for name: String) -> [Int] {
        let key = Normalise.key(name)
        guard !key.isEmpty else { return [] }
        return candidates(hash: FNV1a.hash(key))
    }

    func candidates(hash: UInt64) -> [Int] {
        hashes.withUnsafeBufferPointer { keys in
            var low = 0
            var high = keys.count
            while low < high {
                let mid = low + (high - low) / 2
                if keys[mid] < hash { low = mid + 1 } else { high = mid }
            }
            guard low < keys.count, keys[low] == hash else { return [] }

            var found: [Int] = []
            return rows.withUnsafeBufferPointer { values in
                var i = low
                while i < keys.count, keys[i] == hash {
                    found.append(Int(values[i]))
                    i += 1
                }
                return found
            }
        }
    }
}
