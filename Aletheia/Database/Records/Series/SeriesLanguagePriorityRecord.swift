//
//  SeriesLanguagePriorityRecord.swift
//  Aletheia
//
//  Created by Angelo Carasig on 8/8/2026.
//

import Foundation
import GRDB
import Tagged

struct SeriesLanguagePriorityRecord: Codable, DatabaseRecord {
    typealias ID = Tagged<Self, Int64>
    private(set) var id: ID?

    private(set) var seriesId: SeriesRecord.ID
    var language: LanguageCode
    var priority: Int

    init(seriesId: SeriesRecord.ID, language: LanguageCode, priority: Int) {
        self.id = nil
        self.seriesId = seriesId
        self.language = language
        self.priority = priority
    }
}

// MARK: - DatabaseRecord

extension SeriesLanguagePriorityRecord {
    static var databaseTableName: String {
        "series_language_priority"
    }

    enum Columns {
        static let id = Column(CodingKeys.id)
        static let seriesId = Column(CodingKeys.seriesId)

        static let language = Column(CodingKeys.language)
        static let priority = Column(CodingKeys.priority)
    }

    static func createTable(db: Database) throws {
        try db.create(table: databaseTableName, options: [.ifNotExists]) { t in
            t.autoIncrementedPrimaryKey(Columns.id.name)

            t.belongsTo(SeriesRecord.databaseTableName, onDelete: .cascade, indexed: false)

            t.column(Columns.language.name, .text).notNull()
            t.column(Columns.priority.name, .integer).notNull()

            t.uniqueKey([Columns.seriesId.name, Columns.language.name])
        }
    }

    static func createIndexes(db: Database) throws {
        try db.create(
            index: "idx_series_language_priority_seriesId",
            on: databaseTableName,
            columns: [Columns.seriesId.name],
            ifNotExists: true
        )

        try db.create(
            index: "idx_series_language_priority_covering",
            on: databaseTableName,
            columns: [
                Columns.seriesId.name,
                Columns.language.name,
                Columns.priority.name,
            ],
            ifNotExists: true
        )
    }

    mutating func didInsert(_ inserted: InsertionSuccess) {
        id = ID(rawValue: inserted.rowID)
    }
}

// MARK: - Seeding

extension SeriesLanguagePriorityRecord {
    static func seedDefaults(for seriesId: SeriesRecord.ID, in db: Database) throws {
        for (index, language) in LanguageCode.defaultPriority.enumerated() {
            var row = SeriesLanguagePriorityRecord(
                seriesId: seriesId,
                language: language,
                priority: index
            )
            try row.insert(db, onConflict: .ignore)
        }
    }
}

// MARK: - Associations

extension SeriesLanguagePriorityRecord {
    static let series = belongsTo(SeriesRecord.self)

    var series: QueryInterfaceRequest<SeriesRecord> {
        request(for: SeriesLanguagePriorityRecord.series)
    }
}
