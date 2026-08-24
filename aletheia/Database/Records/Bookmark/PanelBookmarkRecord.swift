//
//  PanelBookmarkRecord.swift
//  aletheia
//
//  Created by Angelo Carasig on 22/8/2026.
//

import Foundation
import GRDB
import Tagged

struct PanelBookmarkRecord: Codable, Equatable, DatabaseRecord {
    typealias ID = Tagged<Self, Int64>
    private(set) var id: ID?

    var seriesId: SeriesRecord.ID
    var seriesTitle: String

    var chapterNumber: Double
    var chapterTitle: String

    var index: Int

    var path: String

    var note: String?

    var createdDate: Date = .now
}

// MARK: - DatabaseRecord

extension PanelBookmarkRecord {
    static var databaseTableName: String {
        "panel_bookmark"
    }

    enum Columns {
        static let id = Column(CodingKeys.id)
        static let seriesId = Column(CodingKeys.seriesId)
        static let seriesTitle = Column(CodingKeys.seriesTitle)
        static let chapterNumber = Column(CodingKeys.chapterNumber)
        static let chapterTitle = Column(CodingKeys.chapterTitle)
        static let index = Column(CodingKeys.index)
        static let path = Column(CodingKeys.path)
        static let note = Column(CodingKeys.note)
        static let createdDate = Column(CodingKeys.createdDate)
    }

    static func createTable(db: Database) throws {
        try db.create(table: databaseTableName, options: [.ifNotExists]) { t in
            t.autoIncrementedPrimaryKey(Columns.id.name)
            t.column(Columns.seriesId.name, .integer).notNull()
            t.column(Columns.seriesTitle.name, .text).notNull()
            t.column(Columns.chapterNumber.name, .double).notNull()
            t.column(Columns.chapterTitle.name, .text).notNull()
            t.column(Columns.index.name, .integer).notNull()
            t.column(Columns.path.name, .text).notNull()
            t.column(Columns.note.name, .text)
            t.column(Columns.createdDate.name, .datetime).notNull()
        }
    }

    static func createIndexes(db: Database) throws {
        try db.create(
            index: "idx_panel_bookmark_seriesId_chapterNumber",
            on: databaseTableName,
            columns: [Columns.seriesId.name, Columns.chapterNumber.name],
            ifNotExists: true
        )

        try db.create(
            index: "idx_panel_bookmark_createdDate",
            on: databaseTableName,
            columns: [Columns.createdDate.name],
            ifNotExists: true
        )
    }

    mutating func didInsert(_ inserted: InsertionSuccess) {
        id = ID(rawValue: inserted.rowID)
    }
}

// MARK: - Intent
