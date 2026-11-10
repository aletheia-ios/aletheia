//
//  MetadataRecord.swift
//  Aletheia
//
//  Created by Angelo Carasig on 13/8/2026.
//

import Foundation
import GRDB
import Tagged

struct MetadataRecord: Codable, DatabaseRecord, UniqueRecord {
    typealias ID = Tagged<Self, Int64>
    private(set) var id: ID?

    private(set) var seriesId: SeriesRecord.ID

    var originId: OriginRecord.ID?
    var trackerId: SeriesTrackerRecord.ID?

    private(set) var supplier: String

    var synopsis: String
    var classification: Classification
    var publication: Publication
    var fetchedDate: Date = .distantPast

    var detached: Bool {
        originId == nil && trackerId == nil
    }

    init(
        seriesId: SeriesRecord.ID,
        originId: OriginRecord.ID? = nil,
        trackerId: SeriesTrackerRecord.ID? = nil,
        supplier: String,
        synopsis: String,
        classification: Classification,
        publication: Publication,
        fetchedDate: Date = .distantPast
    ) {
        self.id = nil
        self.seriesId = seriesId
        self.originId = originId
        self.trackerId = trackerId
        self.supplier = supplier
        self.synopsis = synopsis
        self.classification = classification
        self.publication = publication
        self.fetchedDate = fetchedDate
    }
}

// MARK: - Supplier identity

extension MetadataRecord {
    static func supplier(source: String, origin: String) -> String {
        "source:\(source):\(origin)"
    }

    static func supplier(tracker: Tracker) -> String {
        "tracker:\(tracker.rawValue)"
    }
}

// MARK: - DatabaseRecord

extension MetadataRecord {
    static var databaseTableName: String {
        "metadata"
    }

    enum Columns {
        static let id = Column(CodingKeys.id)
        static let seriesId = Column(CodingKeys.seriesId)
        static let originId = Column(CodingKeys.originId)
        static let trackerId = Column(CodingKeys.trackerId)
        static let supplier = Column(CodingKeys.supplier)

        static let synopsis = Column(CodingKeys.synopsis)
        static let classification = Column(CodingKeys.classification)
        static let publication = Column(CodingKeys.publication)
        static let fetchedDate = Column(CodingKeys.fetchedDate)
    }

    static func createTable(db: Database) throws {
        try db.create(table: databaseTableName, options: [.ifNotExists]) { t in
            t.autoIncrementedPrimaryKey(Columns.id.name)

            t.belongsTo(SeriesRecord.databaseTableName, onDelete: .cascade, indexed: false)

            t.column(Columns.originId.name, .integer)
                .references(OriginRecord.databaseTableName, onDelete: .setNull)
            t.column(Columns.trackerId.name, .integer)
                .references(SeriesTrackerRecord.databaseTableName, onDelete: .setNull)

            t.column(Columns.supplier.name, .text).notNull()

            t.column(Columns.synopsis.name, .text).notNull()
            t.column(Columns.classification.name, .text).notNull()
            t.column(Columns.publication.name, .text).notNull()
            t.column(Columns.fetchedDate.name, .datetime).notNull()

            t.check(sql: "\(Columns.originId.name) IS NULL OR \(Columns.trackerId.name) IS NULL")

            t.uniqueKey([Columns.seriesId.name, Columns.supplier.name])
        }
    }

    static func createIndexes(db: Database) throws {
        try db.create(
            index: "idx_metadata_originId",
            on: databaseTableName,
            columns: [Columns.originId.name],
            ifNotExists: true
        )

        try db.create(
            index: "idx_metadata_trackerId",
            on: databaseTableName,
            columns: [Columns.trackerId.name],
            ifNotExists: true
        )

        try db.create(
            index: "idx_metadata_seriesId_publication",
            on: databaseTableName,
            columns: [Columns.seriesId.name, Columns.publication.name],
            ifNotExists: true
        )

        try db.create(
            index: "idx_metadata_seriesId_classification",
            on: databaseTableName,
            columns: [Columns.seriesId.name, Columns.classification.name],
            ifNotExists: true
        )
    }

    mutating func didInsert(_ inserted: InsertionSuccess) {
        id = ID(rawValue: inserted.rowID)
    }
}

// MARK: - UniqueRecord

extension MetadataRecord {
    static func uniqueFilter(for instance: Self) -> QueryInterfaceRequest<Self> {
        filter(Columns.seriesId == instance.seriesId && Columns.supplier == instance.supplier)
    }

    static func adopt(
        seriesId: SeriesRecord.ID,
        supplier: String,
        originId: OriginRecord.ID? = nil,
        trackerId: SeriesTrackerRecord.ID? = nil,
        in db: Database
    ) throws -> MetadataRecord {
        var row = try findOrCreate(
            MetadataRecord(
                seriesId: seriesId,
                originId: originId,
                trackerId: trackerId,
                supplier: supplier,
                synopsis: "",
                classification: .Unknown,
                publication: .Unknown
            ),
            in: db
        )

        if row.originId != originId || row.trackerId != trackerId {
            _ = try row.updateChanges(db) {
                $0.originId = originId
                $0.trackerId = trackerId
            }
        }

        return row
    }
}

// MARK: - Associations

extension MetadataRecord {
    static let series = belongsTo(SeriesRecord.self)
    static let origin = belongsTo(OriginRecord.self)
    static let tracker = belongsTo(SeriesTrackerRecord.self)
}
