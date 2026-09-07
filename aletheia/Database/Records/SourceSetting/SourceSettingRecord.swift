//
//  SourceSettingRecord.swift
//  aletheia
//
//  Created by Angelo Carasig on 5/9/2026.
//

import Foundation
import GRDB
import Tagged

struct SourceSettingRecord: Codable, DatabaseRecord {
    typealias ID = Tagged<Self, Int64>
    private(set) var id: ID?

    var sourceSlug: String
    var settingId: String
    var value: String

    init(sourceSlug: String, settingId: String, value: String) {
        self.id = nil

        self.sourceSlug = sourceSlug
        self.settingId = settingId
        self.value = value
    }
}

extension SourceSettingRecord {
    static var databaseTableName: String {
        "source_setting"
    }

    enum Columns {
        static let id = Column(CodingKeys.id)

        static let sourceSlug = Column(CodingKeys.sourceSlug)
        static let settingId = Column(CodingKeys.settingId)
        static let value = Column(CodingKeys.value)
    }

    static func createTable(db: Database) throws {
        try db.create(table: databaseTableName, options: [.ifNotExists]) { t in
            t.autoIncrementedPrimaryKey(Columns.id.name)

            t.column(Columns.sourceSlug.name, .text).notNull()
                .references(
                    SourceRecord.databaseTableName, column: SourceRecord.Columns.slug.name,
                    onDelete: .cascade)

            t.column(Columns.settingId.name, .text).notNull()
            t.column(Columns.value.name, .text).notNull()

            t.uniqueKey([Columns.sourceSlug.name, Columns.settingId.name])
        }
    }

    static func createIndexes(db: Database) throws {
        try db.create(
            index: "idx_source_setting_sourceSlug", on: databaseTableName,
            columns: [Columns.sourceSlug.name], ifNotExists: true)
    }

    mutating func didInsert(_ inserted: InsertionSuccess) {
        id = ID(rawValue: inserted.rowID)
    }
}
