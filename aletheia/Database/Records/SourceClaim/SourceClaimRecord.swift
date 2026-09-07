//
//  SourceClaimRecord.swift
//  aletheia
//
//  Created by Angelo Carasig on 6/9/2026.
//

import Foundation
import GRDB
import Tagged

struct SourceClaimRecord: Codable, DatabaseRecord {
    typealias ID = Tagged<Self, Int64>
    private(set) var id: ID?

    var slug: String
    var claimantSlug: String
    var claimedDate: Date

    init(slug: String, claimantSlug: String, claimedDate: Date = .now) {
        self.id = nil

        self.slug = slug
        self.claimantSlug = claimantSlug
        self.claimedDate = claimedDate
    }
}

extension SourceClaimRecord {
    static var databaseTableName: String {
        "source_claim"
    }

    enum Columns {
        static let id = Column(CodingKeys.id)

        static let slug = Column(CodingKeys.slug)
        static let claimantSlug = Column(CodingKeys.claimantSlug)
        static let claimedDate = Column(CodingKeys.claimedDate)
    }

    static func createTable(db: Database) throws {
        try db.create(table: databaseTableName, options: [.ifNotExists]) { t in
            t.autoIncrementedPrimaryKey(Columns.id.name)

            t.column(Columns.slug.name, .text).notNull()
                .references(
                    SourceRecord.databaseTableName, column: SourceRecord.Columns.slug.name,
                    onDelete: .cascade)
            t.column(Columns.claimantSlug.name, .text).notNull()
                .references(
                    SourceRecord.databaseTableName, column: SourceRecord.Columns.slug.name,
                    onDelete: .cascade)

            t.column(Columns.claimedDate.name, .datetime).notNull()

            t.uniqueKey([Columns.slug.name, Columns.claimantSlug.name])
        }
    }

    static func createIndexes(db: Database) throws {
        try db.create(
            index: "idx_source_claim_slug", on: databaseTableName, columns: [Columns.slug.name],
            ifNotExists: true)
        try db.create(
            index: "idx_source_claim_claimantSlug", on: databaseTableName,
            columns: [Columns.claimantSlug.name], ifNotExists: true)
    }

    mutating func didInsert(_ inserted: InsertionSuccess) {
        id = ID(rawValue: inserted.rowID)
    }
}

extension SourceClaimRecord {
    static func successors(in db: Database) throws -> [String: String] {
        let rows =
            try SourceClaimRecord
            .order(Columns.claimedDate.asc)
            .fetchAll(db)

        return rows.reduce(into: [:]) { successors, row in
            successors[row.slug] = row.claimantSlug
        }
    }
}
