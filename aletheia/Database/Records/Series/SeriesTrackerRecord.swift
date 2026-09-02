//
//  SeriesTrackerRecord.swift
//  aletheia
//
//  Created by Angelo Carasig on 10/8/2026.
//

import Foundation
import GRDB
import Tagged

struct SeriesTrackerRecord: Codable, DatabaseRecord {
    typealias ID = Tagged<Self, Int64>
    private(set) var id: ID?

    private(set) var seriesId: SeriesRecord.ID
    private(set) var tracker: Tracker

    private(set) var remoteId: Int64

    mutating func adopt(remoteId: Int64) {
        self.remoteId = remoteId
    }
    var remoteEntryId: Int64?

    var remoteTitle: String
    var remoteStatus: Status?
    var remoteProgress: Int
    var remoteScore: Int?
    var totalChapters: Int?

    var pendingProgress: Int?
    var pendingStatus: Status?

    var linkedDate: Date = .now
    var syncedDate: Date = .distantPast
    var attemptedDate: Date = .distantPast
    var syncError: String?

    var isDirty: Bool {
        pendingProgress != nil || pendingStatus != nil
    }

    var failing: Bool {
        syncError != nil
    }

    var isInert: Bool {
        remoteStatus == .completed
    }

    init(
        seriesId: SeriesRecord.ID,
        tracker: Tracker,
        remoteId: Int64,
        remoteEntryId: Int64? = nil,
        remoteTitle: String,
        remoteStatus: Status? = nil,
        remoteProgress: Int = 0,
        remoteScore: Int? = nil,
        totalChapters: Int? = nil
    ) {
        self.id = nil
        self.seriesId = seriesId
        self.tracker = tracker
        self.remoteId = remoteId
        self.remoteEntryId = remoteEntryId
        self.remoteTitle = remoteTitle
        self.remoteStatus = remoteStatus
        self.remoteProgress = remoteProgress
        self.remoteScore = remoteScore
        self.totalChapters = totalChapters
    }
}

// MARK: - DatabaseRecord

extension SeriesTrackerRecord {
    static var databaseTableName: String {
        "series_tracker"
    }

    enum Columns {
        static let id = Column(CodingKeys.id)
        static let seriesId = Column(CodingKeys.seriesId)
        static let tracker = Column(CodingKeys.tracker)

        static let remoteId = Column(CodingKeys.remoteId)
        static let remoteEntryId = Column(CodingKeys.remoteEntryId)
        static let remoteTitle = Column(CodingKeys.remoteTitle)
        static let remoteStatus = Column(CodingKeys.remoteStatus)
        static let remoteProgress = Column(CodingKeys.remoteProgress)
        static let remoteScore = Column(CodingKeys.remoteScore)
        static let totalChapters = Column(CodingKeys.totalChapters)

        static let pendingProgress = Column(CodingKeys.pendingProgress)
        static let pendingStatus = Column(CodingKeys.pendingStatus)

        static let linkedDate = Column(CodingKeys.linkedDate)
        static let syncedDate = Column(CodingKeys.syncedDate)
        static let attemptedDate = Column(CodingKeys.attemptedDate)
        static let syncError = Column(CodingKeys.syncError)
    }

    static func createTable(db: Database) throws {
        try db.create(table: databaseTableName, options: [.ifNotExists]) { t in
            t.autoIncrementedPrimaryKey(Columns.id.name)

            t.belongsTo(SeriesRecord.databaseTableName, onDelete: .cascade, indexed: false)

            t.column(Columns.tracker.name, .text).notNull()

            t.column(Columns.remoteId.name, .integer).notNull()
            t.column(Columns.remoteEntryId.name, .integer)
            t.column(Columns.remoteTitle.name, .text).notNull()
            t.column(Columns.remoteStatus.name, .text)
            t.column(Columns.remoteProgress.name, .integer).notNull().defaults(to: 0)
            t.column(Columns.remoteScore.name, .integer)
            t.column(Columns.totalChapters.name, .integer)

            t.column(Columns.pendingProgress.name, .integer)
            t.column(Columns.pendingStatus.name, .text)

            t.column(Columns.linkedDate.name, .datetime).notNull()
            t.column(Columns.syncedDate.name, .datetime).notNull()
            t.column(Columns.attemptedDate.name, .datetime).notNull()
            t.column(Columns.syncError.name, .text)

            t.uniqueKey([Columns.seriesId.name, Columns.tracker.name])
        }
    }

    static func createIndexes(db: Database) throws {
        try db.create(
            index: "idx_series_tracker_seriesId",
            on: databaseTableName,
            columns: [Columns.seriesId.name],
            ifNotExists: true
        )

        try db.create(
            index: "idx_series_tracker_remote",
            on: databaseTableName,
            columns: [Columns.tracker.name, Columns.remoteId.name],
            ifNotExists: true
        )

        try db.create(
            index: "idx_series_tracker_pending",
            on: databaseTableName,
            columns: [Columns.seriesId.name],
            options: .ifNotExists,
            condition: Columns.pendingProgress != nil
        )

        try db.create(
            index: "idx_series_tracker_failing",
            on: databaseTableName,
            columns: [Columns.seriesId.name],
            options: .ifNotExists,
            condition: Columns.syncError != nil
        )
    }

    mutating func didInsert(_ inserted: InsertionSuccess) {
        id = ID(rawValue: inserted.rowID)
    }
}

// MARK: - Associations

extension SeriesTrackerRecord {
    static let series = belongsTo(SeriesRecord.self)

    var series: QueryInterfaceRequest<SeriesRecord> {
        request(for: SeriesTrackerRecord.series)
    }
}

extension SeriesRecord {
    static let trackers = hasMany(SeriesTrackerRecord.self)

    var trackers: QueryInterfaceRequest<SeriesTrackerRecord> {
        request(for: SeriesRecord.trackers)
    }
}
