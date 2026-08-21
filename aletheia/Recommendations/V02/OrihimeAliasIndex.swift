//
//  OrihimeAliasIndex.swift
//  aletheia
//
//  Created by Angelo Carasig on 21/8/2026.
//

import Foundation

struct OrihimeAliasIndex: Sendable {
    private let keysBlob: Data
    private let rows: MappedArray<Int32>
    private let offsets: [Int]

    init(bundle: OrihimeBundle) throws {
        keysBlob = try bundle.blob("aliases/keys.txt")
        rows = try bundle.array("aliases/rows.npy", of: Int32.self)

        var built: [Int] = []
        built.reserveCapacity(rows.count + 1)
        var lineStart = keysBlob.startIndex
        for i in keysBlob.indices where keysBlob[i] == 0x0A {
            built.append(lineStart)
            lineStart = i + 1
        }
        if lineStart < keysBlob.endIndex { built.append(lineStart) }
        built.append(keysBlob.endIndex)
        offsets = built

        guard offsets.count - 1 == rows.count else {
            throw RecommenderError.malformed(
                file: "aliases/keys.txt",
                reason: "\(offsets.count - 1) keys, \(rows.count) rows - counts disagree")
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
        let target = Normalise.key(name)
        guard !target.isEmpty, let anchor = search(target) else { return [] }

        var lo = anchor
        while lo > 0, line(lo - 1) == target { lo -= 1 }
        var hi = anchor
        while hi + 1 < rows.count, line(hi + 1) == target { hi += 1 }

        return rows.withUnsafeBufferPointer { values in
            (lo...hi).map { Int(values[$0]) }
        }
    }

    private func search(_ target: String) -> Int? {
        var low = 0
        var high = rows.count - 1
        while low <= high {
            let mid = (low + high) / 2
            let text = line(mid)
            if text == target { return mid }
            if text < target { low = mid + 1 } else { high = mid - 1 }
        }
        return nil
    }

    private func line(_ index: Int) -> String {
        var end = offsets[index + 1]
        if end > offsets[index], keysBlob[end - 1] == 0x0A {
            end -= 1
            if end > offsets[index], keysBlob[end - 1] == 0x0D { end -= 1 }
        }
        return String(decoding: keysBlob[offsets[index]..<end], as: UTF8.self)
    }
}
