//
//  SeriesRecommendationRecord.swift
//  aletheia
//
//  Created by Angelo Carasig on 20/8/2026.
//

import Foundation
import GRDB
import Tagged

struct SeriesRecommendationRecord: Codable, Hashable, DatabaseRecord {
    typealias ID = Tagged<Self, Int64>
    private(set) var id: ID?

    private(set) var seriesId: SeriesRecord.ID
    private(set) var packId: String

    var catalogId: Int64?

    var fingerprint: String

    var rail: Data

    var computedDate: Date = .now

    init(
        seriesId: SeriesRecord.ID,
        packId: String,
        catalogId: Int64?,
        fingerprint: String,
        rail: Data
    ) {
        self.id = nil
        self.seriesId = seriesId
        self.packId = packId
        self.catalogId = catalogId
        self.fingerprint = fingerprint
        self.rail = rail
    }
}

// MARK: - DatabaseRecord

extension SeriesRecommendationRecord {
    static var databaseTableName: String {
        "series_recommendation"
    }

    enum Columns {
        static let id = Column(CodingKeys.id)
        static let seriesId = Column(CodingKeys.seriesId)
        static let packId = Column(CodingKeys.packId)
        static let catalogId = Column(CodingKeys.catalogId)
        static let fingerprint = Column(CodingKeys.fingerprint)
        static let rail = Column(CodingKeys.rail)
        static let computedDate = Column(CodingKeys.computedDate)
    }

    static func createTable(db: Database) throws {
        try db.create(table: databaseTableName, options: [.ifNotExists]) { t in
            t.autoIncrementedPrimaryKey(Columns.id.name)

            t.belongsTo(SeriesRecord.databaseTableName, onDelete: .cascade, indexed: false)

            t.column(Columns.packId.name, .text).notNull()
            t.column(Columns.catalogId.name, .integer)
            t.column(Columns.fingerprint.name, .text).notNull()
            t.column(Columns.rail.name, .blob).notNull()
            t.column(Columns.computedDate.name, .datetime).notNull()

            t.uniqueKey([Columns.seriesId.name, Columns.packId.name])
        }
    }

    static func createIndexes(db: Database) throws {
        try db.create(
            index: "idx_series_recommendation_seriesId",
            on: databaseTableName,
            columns: [Columns.seriesId.name],
            ifNotExists: true
        )
    }

    mutating func didInsert(_ inserted: InsertionSuccess) {
        id = ID(rawValue: inserted.rowID)
    }
}

// MARK: - Associations

extension SeriesRecommendationRecord {
    static let series = belongsTo(SeriesRecord.self)

    var series: QueryInterfaceRequest<SeriesRecord> {
        request(for: SeriesRecommendationRecord.series)
    }
}
