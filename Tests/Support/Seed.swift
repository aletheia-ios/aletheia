//
//  Seed.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import GRDB

@testable import Aletheia

enum Seed {
    static let url = URL(string: "https://example.test")!

    @discardableResult
    static func source(
        _ slug: String = "moe.test.source",
        disabled: Bool = false,
        installed: Bool = true,
        in db: Database
    ) throws -> SourceRecord {
        var source = SourceRecord(
            slug: slug, name: slug, hash: "", baseURL: url, referer: url,
            disabled: disabled, installed: installed)
        try source.insert(db)
        return source
    }

    @discardableResult
    static func series(
        title: String? = nil,
        inLibrary: Bool = true,
        configure: (inout SeriesRecord) -> Void = { _ in },
        in db: Database
    ) throws -> SeriesRecord {
        var series = SeriesRecord()
        series.inLibrary = inLibrary
        configure(&series)
        try series.insert(db)
        try SeriesLanguagePriorityRecord.seedDefaults(for: series.id!, in: db)
        if let title {
            let record = try TitleRecord.findOrCreate(
                TitleRecord(id: nil, seriesId: series.id!, metadataId: nil, value: title), in: db)
            series.preferredTitleId = record.id
            try series.update(db)
        }
        return series
    }

    @discardableResult
    static func origin(
        _ slug: String = "origin",
        series: SeriesRecord,
        source: SourceRecord?,
        priority: Int = 0,
        in db: Database
    ) throws -> OriginRecord {
        var origin = OriginRecord(
            seriesId: series.id!, sourceId: source?.id, slug: slug, url: "", priority: priority)
        try origin.insert(db)
        return origin
    }

    @discardableResult
    static func chapter(
        _ number: Double,
        origin: OriginRecord,
        scanlator: String = "Group",
        language: LanguageCode = .english,
        progress: Double = 0,
        path: String? = nil,
        in db: Database
    ) throws -> ChapterRecord {
        let group = try ScanlatorRecord.findOrCreate(
            ScanlatorRecord(id: nil, name: scanlator), in: db)
        var chapter = ChapterRecord(
            id: nil, originId: origin.id!, scanlatorId: group.id!,
            slug: "\(origin.slug)-\(language)-\(number)", title: "", number: number,
            publishedDate: .now, language: language, progress: progress, lastReadDate: nil,
            url: url, path: path)
        try chapter.insert(db)
        return chapter
    }

    @discardableResult
    static func collection(
        _ name: String,
        rule: Rule? = nil,
        ruleEnabled: Bool = true,
        in db: Database
    ) throws -> CollectionRecord {
        var collection = CollectionRecord(
            id: nil, name: name, rule: try rule?.encoded(), ruleEnabled: ruleEnabled)
        try collection.insert(db)
        return collection
    }

    @discardableResult
    static func member(
        _ series: SeriesRecord,
        of collection: CollectionRecord,
        order: Int = 0,
        in db: Database
    ) throws -> SeriesCollectionRecord {
        var link = SeriesCollectionRecord(
            id: nil, seriesId: series.id!, collectionId: collection.id!, order: order)
        try link.insert(db)
        return link
    }
}
