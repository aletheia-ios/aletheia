//
//  TagVocabularyTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Testing
@testable import aletheia

@Suite("TagVocabulary")
struct TagVocabularyTests {

    private static let manifest = """
        {"formatVersion":1,"titleCount":0,"tagVocabSize":3,"types":[],"orientations":[],"ratingLadder":[],
         "yearUnknown":0,"files":{},
         "constants":{"wTag":1,"wEmbed":1,"wTfidf":1,"wYear":1,"yearTau":1,"tagSaturate":1,"ancestorDecay":0.5,
                      "typeBoost":1,"confidenceStrong":1,"confidenceFair":1}}
        """

    private static let document = """
        {"vocab":{"Action":0,"Romance":1,"^Genre":2},"idf":[1,1,1],"ancestors":{"Action":["Genre"]},
         "tagAliases":{"fight":"Action"},"typeWords":{"manhwa":"manhwa"},"tagWeights":{"defining":2}}
        """

    private func vocabulary(_ document: String = Self.document) throws -> TagVocabulary {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try Data(Self.manifest.utf8).write(to: folder.appending(path: "manifest.json"))
        try Data(document.utf8).write(to: folder.appending(path: "tagvocab.json"))
        let bundle = try ModelBundle.load(from: .appBundle(try #require(Bundle(url: folder))))
        return try TagVocabulary(bundle: bundle)
    }

    @Test
    func encodesWithAncestor() throws {
        let vocabulary = try vocabulary()

        let sparse = vocabulary.encode(["action"])

        #expect(sparse.columns == [0, 2])
        #expect(sparse.values[0] > sparse.values[1])
        let norm = sparse.values.reduce(0) { $0 + $1 * $1 }
        #expect(abs(norm - 1) < 0.0001)
    }

    @Test
    func aliasResolves() throws {
        let vocabulary = try vocabulary()

        let alias = vocabulary.encode(["Fight"])
        let canonical = vocabulary.encode(["Action"])

        #expect(alias.columns == canonical.columns)
        #expect(alias.values == canonical.values)
    }

    @Test
    func unknownIsEmpty() throws {
        let vocabulary = try vocabulary()

        let sparse = vocabulary.encode(["Cooking", ""])

        #expect(sparse.columns.isEmpty)
        #expect(sparse.values.isEmpty)
    }

    @Test
    func strengthWeighs() throws {
        let vocabulary = try vocabulary()

        let plain = vocabulary.encode(["Action"])
        let defining = vocabulary.encode(["Action"], strengths: ["Action": "defining"])
        let unknown = vocabulary.encode(["Action"], strengths: ["Action": "passing"])

        #expect(defining.values[1] > plain.values[1])
        #expect(unknown.values == plain.values)
    }

    @Test
    func namesDropAncestors() throws {
        let vocabulary = try vocabulary()

        let names = vocabulary.names(for: [1, 2, 0, 99])

        #expect(names == ["Romance", "Action"])
    }

    @Test
    func typeHints() throws {
        let vocabulary = try vocabulary()

        let found = vocabulary.hints(in: "The MANHWA Story")
        let none = vocabulary.hints(in: "Plain Title")

        #expect(found == ["manhwa"])
        #expect(none.isEmpty)
    }

    @Test
    func mismatchedIdf() throws {
        let broken = Self.document.replacingOccurrences(of: "\"idf\":[1,1,1]", with: "\"idf\":[1]")

        #expect(throws: RecommenderError.self) { try vocabulary(broken) }
    }
}
