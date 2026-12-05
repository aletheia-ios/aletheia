//
//  V4CatalogueTests.swift
//  Tests
//
//  Created by Angelo Carasig on 18/10/2026.
//

import Foundation
import GRDB
import Testing

@testable import Aletheia

@Suite("V4Catalogue.tagEntries")
struct V4CatalogueTagEntriesTests {

    @Test
    func dropsSpoilers() {
        let blob = Data([0x36, 0x00, 0x01, 0xA6, 0x00, 0x09, 0x01, 0x02, 0x04, 0x07])

        let entries = V4Catalogue.tagEntries(blob)

        #expect(entries.map(\.column) == [0x36, 0x0201])
        #expect(entries.map(\.tier) == [1, 4])
    }

    @Test
    func empty() {
        let columns = V4Catalogue.tagEntries(nil)

        #expect(columns.isEmpty)
    }
}

@Suite(
    "V4Catalogue",
    .enabled(
        if: FileManager.default.fileExists(
            atPath: V4Reference.catalogue.path(percentEncoded: false)),
        "needs ml-models' v4 export on disk"))
struct V4CatalogueTests {

    @Test
    func keepsRankOrder() throws {
        let catalogue = try V4Catalogue(url: V4Reference.catalogue)
        let ids: [Int32] = try catalogue.reader.read { db in
            try Int32.fetchAll(db, sql: "SELECT id FROM series ORDER BY row DESC LIMIT 3")
        }

        let cards = try catalogue.recommendations(for: [ids[0], -7, ids[1], ids[2]])

        #expect(cards.map(\.id) == ids)
        #expect(cards.allSatisfy { !$0.title.isEmpty })
    }

    @Test
    func tagsByKey() throws {
        let catalogue = try V4Catalogue(url: V4Reference.catalogue)

        let tags = try catalogue.tags()

        #expect(tags["swordplay"] == V3Tag(name: "Swordplay", genre: false))
    }
}

enum V4Reference {
    static let package = URL(
        fileURLWithPath: "/Users/admin/Repositories/aigis/data/packs/v4/2026.10.17/v4.mlpackage")
    static let catalogue = package.appending(path: "Data/aletheia/catalogue.sqlite")
    static let cases = URL(
        fileURLWithPath: "/Volumes/Main/Repositories/ml-models/data/coreml/v4/reference.json")

    static var hasPackage: Bool {
        FileManager.default.fileExists(atPath: catalogue.path(percentEncoded: false))
    }

    static var isAvailable: Bool {
        hasPackage && FileManager.default.fileExists(atPath: cases.path(percentEncoded: false))
    }
}
