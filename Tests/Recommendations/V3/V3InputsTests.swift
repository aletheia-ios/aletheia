//
//  V3InputsTests.swift
//  Tests
//
//  Created by Angelo Carasig on 6/10/2026.
//

import Foundation
import SentencepieceTokenizer
import Testing

@testable import Aletheia

@Suite("V3Inputs", .enabled(if: V3Reference.isAvailable, "needs ml-models' v3i export on disk"))
struct V3InputsTests {
    private let tokenizer = try! SentencepieceTokenizer(
        modelPath: V3Reference.sentencepiece.path(percentEncoded: false), tokenOffset: 0)

    private func inputs(_ seed: V3Seed, tags: [String: V3Tag] = [:]) throws -> V3Inputs {
        try V3Inputs(seed, tags: tags, tokenizer: tokenizer, cover: nil, ceiling: 1)
    }

    @Test
    func titleHashes() throws {
        let inputs = try inputs(
            V3Seed(titles: ["Solo Leveling", "solo  leveling", " ", "SOLO LEVELING"]))

        let (high, low) = V3Text.key("Solo Leveling")
        let values = try #require(inputs.arrays["title_hashes"]).values
        #expect(Array(values.prefix(2)) == [high, low])
        #expect(values.dropFirst(2).allSatisfy { $0 == 0 })
        #expect(inputs.arrays["title_hashes"]?.shape == [16, 2])
    }

    @Test
    func scalars() throws {
        let seed = V3Seed(
            titles: ["X"], type: .manhua, classification: .Explicit, publication: .Hiatus,
            year: nil, chapters: 0)

        let arrays = try inputs(seed).arrays

        #expect(arrays["type"]?.values == [2])
        #expect(arrays["rating"]?.values == [2])
        #expect(arrays["status"]?.values == [2])
        #expect(arrays["year"]?.values == [V3Inputs.unknownYear])
        #expect(arrays["chapters"]?.values == [-1])
        #expect(arrays["publisher_hashes"]?.values == [0, 0, 0, 0])
        #expect(arrays["ceiling"]?.values == [1])
        #expect(arrays["has_cover"]?.values == [0])
    }

    @Test
    func premiseFlags() throws {
        let arrays = try inputs(
            V3Seed(titles: ["X"], synopsis: "  She was Reincarnated as the villainess.  ")
        ).arrays

        #expect(arrays["synopsis_flags"]?.values == [0, 1, 0, 0, 1, 0])
        #expect(
            arrays["synopsis_chars"]?.values
                == [Int32("She was Reincarnated as the villainess.".unicodeScalars.count)])
    }

    @Test
    func titleDocument() throws {
        let tags = [
            "isekai": V3Tag(name: "Isekai", genre: false),
            "fantasy": V3Tag(name: "Fantasy", genre: true),
        ]
        let seed = V3Seed(titles: ["Mushoku"], tags: ["ISEKAI", "Fantasy", "Homebrew Tag"])

        let arrays = try inputs(seed, tags: tags).arrays

        let (expected, _) = try V3Inputs.tokens(
            "query: Mushoku. Genres: Fantasy. Tags: Isekai.", tokenizer)
        let ids = try #require(arrays["text_ids"]).values
        #expect(Array(ids.prefix(V3Inputs.textLength)) == expected)
        #expect(arrays["text_ids"]?.shape == [3, V3Inputs.textLength])
    }

    @Test
    func tokens() throws {
        let (ids, mask) = try V3Inputs.tokens("query: hi", tokenizer)

        let real = mask.filter { $0 == 1 }.count
        #expect(ids.count == V3Inputs.textLength)
        #expect(ids.first == 0)
        #expect(ids[real - 1] == 2)
        #expect(ids[real...].allSatisfy { $0 == 1 })
        #expect(mask[real...].allSatisfy { $0 == 0 })
    }
}

enum V3Reference {
    static let package = URL(
        fileURLWithPath: "/Users/admin/Repositories/ml-models/export/v3-5.mlpackage")
    static let sentencepiece = package.appending(path: "Data/aletheia/sentencepiece.bpe.model")
    static let cases = URL(
        fileURLWithPath: "/Users/admin/Repositories/ml-models/data/coreml/reference.json")

    static var isAvailable: Bool {
        FileManager.default.fileExists(atPath: sentencepiece.path(percentEncoded: false))
    }
}
