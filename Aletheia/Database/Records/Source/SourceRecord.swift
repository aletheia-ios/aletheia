//
//  SourceRecord.swift
//  Aletheia
//
//  Created by Angelo Carasig on 4/8/2026.
//

import Foundation
import GRDB
import Tagged

struct SourceRecord: Codable, DatabaseRecord {
    typealias ID = Tagged<Self, Int64>
    private(set) var id: ID?

    var slug: String
    var name: String
    var hash: String

    var version: String = ""
    var contractVersion: String = ""

    var adult: Bool = false

    var listURL: URL?
    var installedDate: Date?
    var packagePath: String?

    var baseURL: URL
    var referer: URL

    var pinned: Bool = false
    var disabled: Bool = false
    var installed: Bool = true

    var hideFromSearch: SearchVisibility = .unset
    var requiresFaceId: Bool = false

    var activityVisibility: Visibility = .unset
    var insightsVisibility: Visibility = .unset
    var hideFromRecommendations: Visibility = .unset

    init(
        slug: String,
        name: String,
        hash: String,

        baseURL: URL,
        referer: URL,

        version: String = "",
        contractVersion: String = "",
        adult: Bool = false,

        listURL: URL? = nil,
        installedDate: Date? = nil,
        packagePath: String? = nil,

        pinned: Bool = false,
        disabled: Bool = false,
        installed: Bool = true,

        hideFromSearch: SearchVisibility = .unset,
        requiresFaceId: Bool = false
    ) {
        self.id = nil

        self.slug = slug
        self.name = name
        self.hash = hash

        self.baseURL = baseURL
        self.referer = referer

        self.version = version
        self.contractVersion = contractVersion
        self.adult = adult

        self.listURL = listURL
        self.installedDate = installedDate
        self.packagePath = packagePath

        self.pinned = pinned
        self.disabled = disabled
        self.installed = installed

        self.hideFromSearch = hideFromSearch
        self.requiresFaceId = requiresFaceId
    }
}

extension SourceRecord {
    var activityDefault: Visibility {
        adult ? .hidden : requiresFaceId ? .blurred : .shown
    }

    var insightsDefault: Visibility {
        adult || requiresFaceId ? .blurred : .shown
    }

    var recommendationsDefault: Visibility {
        adult ? .hidden : .shown
    }
}

extension SourceRecord {
    init(package: SourcePackage, descriptor: SourceDescriptor) {
        self.init(
            slug: descriptor.slug,
            name: descriptor.name,
            hash: package.record.sha256,
            baseURL: descriptor.baseURL,
            referer: descriptor.referer,
            version: descriptor.version,
            contractVersion: descriptor.contractVersion.description,
            adult: descriptor.adultOnly,
            listURL: package.record.listURL,
            installedDate: package.record.installedDate,
            packagePath: Constants.Paths.relative(package.directory)
        )
    }
}

// MARK: - DatabaseRecord

extension SourceRecord {
    static var databaseTableName: String {
        "source"
    }

    enum Columns {
        static let id = Column(CodingKeys.id)

        static let slug = Column(CodingKeys.slug)
        static let name = Column(CodingKeys.name)
        static let hash = Column(CodingKeys.hash)
        static let baseURL = Column(CodingKeys.baseURL)
        static let referer = Column(CodingKeys.referer)
        static let pinned = Column(CodingKeys.pinned)
        static let disabled = Column(CodingKeys.disabled)
        static let installed = Column(CodingKeys.installed)
        static let hideFromSearch = Column(CodingKeys.hideFromSearch)
        static let requiresFaceId = Column(CodingKeys.requiresFaceId)
        static let version = Column(CodingKeys.version)
        static let contractVersion = Column(CodingKeys.contractVersion)
        static let adult = Column(CodingKeys.adult)
        static let listURL = Column(CodingKeys.listURL)
        static let installedDate = Column(CodingKeys.installedDate)
        static let packagePath = Column(CodingKeys.packagePath)
        static let activityVisibility = Column(CodingKeys.activityVisibility)
        static let insightsVisibility = Column(CodingKeys.insightsVisibility)
        static let hideFromRecommendations = Column(CodingKeys.hideFromRecommendations)
    }

    static func createTable(db: Database) throws {
        try db.create(table: databaseTableName, options: [.ifNotExists]) { t in
            t.autoIncrementedPrimaryKey(Columns.id.name)
            t.column(Columns.slug.name, .text).notNull().unique()
            t.column(Columns.name.name, .text).notNull()
            t.column(Columns.hash.name, .text).notNull()
            t.column(Columns.baseURL.name, .text).notNull()
            t.column(Columns.referer.name, .text).notNull()
            t.column(Columns.pinned.name, .boolean).notNull().defaults(to: false)
            t.column(Columns.disabled.name, .boolean).notNull().defaults(to: false)
            t.column(Columns.installed.name, .boolean).notNull().defaults(to: true)
            t.column(Columns.hideFromSearch.name, .text).notNull().defaults(
                to: SearchVisibility.unset.rawValue)
            t.column(Columns.requiresFaceId.name, .boolean).notNull().defaults(to: false)
            t.column(Columns.version.name, .text).notNull().defaults(to: "")
            t.column(Columns.contractVersion.name, .text).notNull().defaults(to: "")
            t.column(Columns.adult.name, .boolean).notNull().defaults(to: false)
            t.column(Columns.listURL.name, .text)
            t.column(Columns.installedDate.name, .datetime)
            t.column(Columns.packagePath.name, .text)

            for column in [
                Columns.activityVisibility, Columns.insightsVisibility,
                Columns.hideFromRecommendations,
            ] {
                t.column(column.name, .text).notNull().defaults(to: Visibility.unset.rawValue)
            }
        }
    }

    static func createIndexes(db: Database) throws {
        try db.create(
            index: "idx_source_slug", on: databaseTableName, columns: [Columns.slug.name],
            ifNotExists: true)
    }

    mutating func didInsert(_ inserted: InsertionSuccess) {
        id = ID(rawValue: inserted.rowID)
    }
}

// MARK: - Associations

extension SourceRecord {
    static let origins = hasMany(OriginRecord.self)

    var origins: QueryInterfaceRequest<OriginRecord> {
        request(for: SourceRecord.origins)
    }
}

extension SourceRecord {
    var displayedVersion: String {
        #if DEBUG
            if DemoSources.shared != nil { return "" }
        #endif
        return version
    }

    var displayedHash: String {
        #if DEBUG
            if DemoSources.shared != nil { return "" }
        #endif
        return hash
    }

    var displayedListHost: String? {
        #if DEBUG
            if DemoSources.shared != nil { return nil }
        #endif
        return listURL?.host()
    }

    var displayedVersionOrSlug: String {
        #if DEBUG
            if DemoSources.shared != nil { return "" }
        #endif
        return version.isEmpty ? slug : version
    }
}
