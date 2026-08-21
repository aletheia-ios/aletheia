//
//  OrihimeTagVocabulary.swift
//  aletheia
//
//  Created by Angelo Carasig on 21/8/2026.
//

import Foundation

struct OrihimeTagVocabulary: Sendable {
    private struct Entry: Decodable {
        let id: Int
        let name: String
    }

    private let names: [String]
    private let rowOffsets: MappedArray<Int64>
    private let tagIds: MappedArray<Int32>

    init(bundle: OrihimeBundle) throws {
        let data = try bundle.blob("vectors/tags/vocabulary.json")
        let entries = try JSONDecoder().decode([Entry].self, from: data)
        var table = [String](repeating: "", count: entries.count)
        for entry in entries where entry.id < table.count {
            table[entry.id] = entry.name
        }
        names = table
        rowOffsets = try bundle.array("vectors/tags/row_offsets.npy", of: Int64.self)
        tagIds = try bundle.array("vectors/tags/tag_ids.npy", of: Int32.self)
    }

    func names(forRow row: Int) -> [String] {
        rowOffsets.withUnsafeBufferPointer { offsets in
            guard row + 1 < offsets.count else { return [] }
            let lo = Int(offsets[row])
            let hi = Int(offsets[row + 1])
            guard hi > lo else { return [] }
            return tagIds.withUnsafeBufferPointer { ids in
                (lo..<hi).compactMap { i -> String? in
                    let id = Int(ids[i])
                    guard id < names.count else { return nil }
                    return names[id]
                }
            }
        }
    }
}
