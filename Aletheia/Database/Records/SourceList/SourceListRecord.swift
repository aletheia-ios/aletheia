//
//  SourceListRecord.swift
//  Aletheia
//
//  Created by Angelo Carasig on 5/9/2026.
//

import Foundation
import GRDB
import Tagged

struct SourceListRecord: Codable, Hashable, DatabaseRecord {
    typealias ID = Tagged<Self, Int64>
    private(set) var id: ID?

    var url: URL
    var name: String

    var addedDate: Date = .now
    var refreshedDate: Date?

    var etag: String?

    var kind: String = SourceEcosystemID.aletheia

    init(
        url: URL,
        name: String,

        addedDate: Date = .now,
        refreshedDate: Date? = nil,
        etag: String? = nil,
        kind: String = SourceEcosystemID.aletheia
    ) {
        self.id = nil

        self.url = url
        self.name = name

        self.addedDate = addedDate
        self.refreshedDate = refreshedDate
        self.etag = etag
        self.kind = kind
    }
}

extension SourceListRecord {
    static var databaseTableName: String {
        "source_list"
    }

    enum Columns {
        static let id = Column(CodingKeys.id)

        static let url = Column(CodingKeys.url)
        static let name = Column(CodingKeys.name)

        static let addedDate = Column(CodingKeys.addedDate)
        static let refreshedDate = Column(CodingKeys.refreshedDate)
        static let etag = Column(CodingKeys.etag)
        static let kind = Column(CodingKeys.kind)
    }

    static var native: QueryInterfaceRequest<SourceListRecord> {
        filter(Columns.kind == SourceEcosystemID.aletheia)
    }

    static var repositories: QueryInterfaceRequest<SourceListRecord> {
        filter(Columns.kind != SourceEcosystemID.aletheia)
    }

    static func createTable(db: Database) throws {
        try db.create(table: databaseTableName, options: [.ifNotExists]) { t in
            t.autoIncrementedPrimaryKey(Columns.id.name)
            t.column(Columns.url.name, .text).notNull().unique()
            t.column(Columns.name.name, .text).notNull()
            t.column(Columns.addedDate.name, .datetime).notNull()
            t.column(Columns.refreshedDate.name, .datetime)
            t.column(Columns.etag.name, .text)
            t.column(Columns.kind.name, .text).notNull().defaults(to: SourceEcosystemID.aletheia)
        }
    }

    static func createIndexes(db: Database) throws {
        try db.create(
            index: "idx_source_list_url", on: databaseTableName, columns: [Columns.url.name],
            ifNotExists: true)
    }

    mutating func didInsert(_ inserted: InsertionSuccess) {
        id = ID(rawValue: inserted.rowID)
    }
}
