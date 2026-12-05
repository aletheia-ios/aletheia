//
//  SeriesEventRecord.swift
//  Aletheia
//
//  Created by Angelo Carasig on 12/10/2026.
//

import Foundation
import GRDB
import Tagged

struct SeriesEventRecord: Codable, DatabaseRecord {
    typealias ID = Tagged<Self, Int64>
    private(set) var id: ID?

    var seriesId: SeriesRecord.ID
    var seriesTitle: String
    var kind: Kind
    var status: Status
    var relatedId: SeriesRecord.ID?
    var occurredDate: Date
    var localDayKey: Int

    init(
        kind: Kind, seriesId: SeriesRecord.ID, seriesTitle: String, status: Status,
        relatedId: SeriesRecord.ID? = nil, occurredDate: Date = .now
    ) {
        self.kind = kind
        self.seriesId = seriesId
        self.seriesTitle = seriesTitle
        self.status = status
        self.relatedId = relatedId
        self.occurredDate = occurredDate
        self.localDayKey = occurredDate.localDayKey
    }
}

extension SeriesEventRecord {
    enum Kind: String, Codable, CaseIterable {
        case added
        case removed
        case status
        case merged
        case split
        case reset
    }

    static func record(
        _ kind: Kind,
        for seriesId: SeriesRecord.ID,
        related: SeriesRecord.ID? = nil,
        at date: Date = .now,
        in db: Database
    ) throws {
        guard
            let entry =
                try EntryView
                .filter(EntryView.Columns.seriesId == seriesId.rawValue)
                .fetchOne(db)
        else { return }

        var event = SeriesEventRecord(
            kind: kind, seriesId: seriesId, seriesTitle: entry.title, status: entry.status,
            relatedId: related, occurredDate: date)
        try event.insert(db)
    }

    static func lineage(
        of seriesIds: [SeriesRecord.ID],
        in db: Database
    ) throws -> [SeriesRecord.ID: [SeriesRecord.ID]] {
        guard !seriesIds.isEmpty else { return [:] }

        let roots = seriesIds.map { _ in "(?, ?)" }.joined(separator: ", ")
        let linking = [Kind.merged, .reset].map { "'\($0.rawValue)'" }.joined(separator: ", ")

        let rows = try Row.fetchAll(
            db,
            sql: """
                WITH RECURSIVE lineage(root, id) AS (
                    VALUES \(roots)
                    UNION
                    SELECT l.root, e.\(Columns.relatedId.name)
                    FROM lineage l
                    JOIN \(databaseTableName) e ON e.\(Columns.seriesId.name) = l.id
                    WHERE e.\(Columns.kind.name) IN (\(linking))
                      AND e.\(Columns.relatedId.name) IS NOT NULL
                )
                SELECT root, id FROM lineage
                """,
            arguments: StatementArguments(seriesIds.flatMap { [$0.rawValue, $0.rawValue] })
        )

        return Dictionary(grouping: rows, by: { SeriesRecord.ID(rawValue: $0["root"]) })
            .mapValues { $0.map { SeriesRecord.ID(rawValue: $0["id"]) } }
    }

    static func lineage(of seriesId: SeriesRecord.ID, in db: Database) throws -> [SeriesRecord.ID] {
        try lineage(of: [seriesId], in: db)[seriesId] ?? [seriesId]
    }

    static func absorbed(in db: Database) throws -> [SeriesRecord.ID: SeriesRecord.ID] {
        let linking = [Kind.merged, .reset].map(\.rawValue)
        let roots =
            try SeriesRecord.ID.fetchAll(
                db,
                SeriesEventRecord
                    .select(Columns.seriesId)
                    .distinct()
                    .filter(linking.contains(Columns.kind))
                    .filter(Columns.relatedId != nil)
                    .filter(
                        sql:
                            "\(Columns.seriesId.name) IN (SELECT id FROM \(SeriesRecord.databaseTableName))"
                    )
            )

        var absorbed: [SeriesRecord.ID: SeriesRecord.ID] = [:]
        for (root, ids) in try lineage(of: roots, in: db) {
            for id in ids where id != root { absorbed[id] = root }
        }
        return absorbed
    }
}

extension SeriesEventRecord {
    static var databaseTableName: String {
        "series_event"
    }

    enum Columns {
        static let id = Column(CodingKeys.id)
        static let seriesId = Column(CodingKeys.seriesId)
        static let seriesTitle = Column(CodingKeys.seriesTitle)
        static let kind = Column(CodingKeys.kind)
        static let status = Column(CodingKeys.status)
        static let relatedId = Column(CodingKeys.relatedId)
        static let occurredDate = Column(CodingKeys.occurredDate)
        static let localDayKey = Column(CodingKeys.localDayKey)
    }

    static func createTable(db: Database) throws {
        try db.create(table: databaseTableName, options: [.ifNotExists]) { t in
            t.autoIncrementedPrimaryKey(Columns.id.name)
            t.column(Columns.seriesId.name, .integer).notNull()
            t.column(Columns.seriesTitle.name, .text).notNull()
            t.column(Columns.kind.name, .text).notNull()
            t.column(Columns.status.name, .text).notNull()
            t.column(Columns.relatedId.name, .integer)
            t.column(Columns.occurredDate.name, .datetime).notNull()
            t.column(Columns.localDayKey.name, .integer).notNull()
        }
    }

    static func createIndexes(db: Database) throws {
        try db.create(
            index: "idx_series_event_seriesId_occurredDate",
            on: databaseTableName,
            columns: [Columns.seriesId.name, Columns.occurredDate.name],
            ifNotExists: true
        )
    }

    mutating func didInsert(_ inserted: InsertionSuccess) {
        id = ID(rawValue: inserted.rowID)
    }
}
