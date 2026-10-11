//
//  CollectionRecord.swift
//  aletheia
//
//  Created by Angelo Carasig on 4/8/2026.
//

import Foundation
import GRDB
import Tagged

struct CollectionRecord: Codable, DatabaseRecord {
    typealias ID = Tagged<Self, Int64>
    private(set) var id: ID?

    var name: String
    var description: String?

    var rule: Data?
    var ruleEnabled: Bool = true

    var createdDate: Date = .now
    var updatedDate: Date = .now
    var hideFromHome: Bool = false
    var requiresFaceId: Bool = false
    var skipChapterUpdates: Bool = false

    var sort: LibrarySort = .added
    var sortAscending: Bool = false

    var order: Int = 0

    var activityVisibility: Visibility = .unset
    var insightsVisibility: Visibility = .unset
    var hideFromRecommendations: Bool = false
}

extension CollectionRecord {
    var activityDefault: Visibility {
        requiresFaceId ? .blurred : .shown
    }

    var insightsDefault: Visibility {
        requiresFaceId ? .blurred : .shown
    }
}

// MARK: - DatabaseRecord

extension CollectionRecord {
    static var databaseTableName: String {
        "collection"
    }

    enum Columns {
        static let id = Column(CodingKeys.id)
        static let name = Column(CodingKeys.name)
        static let description = Column(CodingKeys.description)
        static let rule = Column(CodingKeys.rule)
        static let ruleEnabled = Column(CodingKeys.ruleEnabled)
        static let createdDate = Column(CodingKeys.createdDate)
        static let updatedDate = Column(CodingKeys.updatedDate)
        static let hideFromHome = Column(CodingKeys.hideFromHome)
        static let requiresFaceId = Column(CodingKeys.requiresFaceId)
        static let skipChapterUpdates = Column(CodingKeys.skipChapterUpdates)
        static let sort = Column(CodingKeys.sort)
        static let sortAscending = Column(CodingKeys.sortAscending)
        static let order = Column(CodingKeys.order)
        static let activityVisibility = Column(CodingKeys.activityVisibility)
        static let insightsVisibility = Column(CodingKeys.insightsVisibility)
        static let hideFromRecommendations = Column(CodingKeys.hideFromRecommendations)
    }

    static let reservedNames: Set<String> = ["all", "library", "uncategorised", "uncategorized"]

    static func isReserved(_ name: String) -> Bool {
        reservedNames.contains(name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
    }

    static func createTable(db: Database) throws {
        let reserved = reservedNames.sorted().map { "'\($0)'" }.joined(separator: ", ")

        try db.create(table: databaseTableName, options: [.ifNotExists]) { t in
            t.autoIncrementedPrimaryKey(Columns.id.name)

            t.column(Columns.name.name, .text)
                .notNull()
                .collate(.localizedCaseInsensitiveCompare)

            t.column(Columns.description.name, .text)
            t.column(Columns.createdDate.name, .datetime).notNull()
            t.column(Columns.updatedDate.name, .datetime).notNull()
            t.column(Columns.hideFromHome.name, .boolean).notNull().defaults(to: false)
            t.column(Columns.requiresFaceId.name, .boolean).notNull().defaults(to: false)

            t.column(Columns.sort.name, .text)
                .notNull()
                .defaults(to: LibrarySort.added.rawValue)
            t.column(Columns.sortAscending.name, .boolean).notNull().defaults(to: false)
            t.column(Columns.order.name, .integer).notNull().defaults(to: 0)

            t.column(Columns.rule.name, .blob)
            t.column(Columns.skipChapterUpdates.name, .boolean).notNull().defaults(to: false)
            t.column(Columns.ruleEnabled.name, .boolean).notNull().defaults(to: true)

            t.column(Columns.activityVisibility.name, .text)
                .notNull()
                .defaults(to: Visibility.unset.rawValue)
            t.column(Columns.insightsVisibility.name, .text)
                .notNull()
                .defaults(to: Visibility.unset.rawValue)
            t.column(Columns.hideFromRecommendations.name, .boolean).notNull().defaults(to: false)

            t.check(sql: "TRIM(LOWER(\(Columns.name.name))) NOT IN (\(reserved))")
        }
    }

    static func createIndexes(db: Database) throws {
        try db.create(
            index: "idx_collection_name", on: databaseTableName, columns: [Columns.name.name],
            ifNotExists: true)
    }

    mutating func didInsert(_ inserted: InsertionSuccess) {
        id = ID(rawValue: inserted.rowID)
    }
}

// MARK: - Associations

extension CollectionRecord {
    static let seriesCollections = hasMany(SeriesCollectionRecord.self)

    static let series = hasMany(
        SeriesRecord.self,
        through: seriesCollections,
        using: SeriesCollectionRecord.series
    ).order(SeriesCollectionRecord.Columns.order)

    var series: QueryInterfaceRequest<SeriesRecord> {
        request(for: CollectionRecord.series)
    }
}
