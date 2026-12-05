//
//  DetailsComposer+Series.swift
//  Aletheia
//
//  Created by Angelo Carasig on 12/8/2026.
//

import Foundation
import GRDB
import Observation
import Tagged

import struct SwiftUI.ImageResource

extension DetailsComposer {
    @MainActor
    @Observable
    final class Series: DetailsApplying, DetailsWriting {
        private(set) var title = ""
        private(set) var cover: URL?
        private(set) var referer: URL?
        private(set) var source: Source?
        private(set) var synopsis: AttributedString?
        private(set) var authors: [String] = []
        private(set) var tags: [String] = []
        private(set) var classification: Classification?
        private(set) var publication: Publication?
        private(set) var readCount = 0
        private(set) var totalCount = 0
        private(set) var lastReadDate: Date?
        private(set) var metadataFetchedDate: Date?
        private(set) var chaptersFetchedDate: Date?
        private(set) var panelCount = 0
        private(set) var panelChapter: Double?
        private(set) var sessionCount = 0
        private(set) var readSeconds = 0
        private(set) var addedDate: Date?
        private(set) var firstReadDate: Date?
        private(set) var finishedDate: Date?
        private(set) var rereads = 0

        private(set) var covers: [Cover] = []
        private(set) var titles: [Title] = []
        private(set) var synopses: [Synopsis] = []
        private(set) var choices: [Metadata] = []

        private(set) var writing: Preference?

        var sourceSlug: String? { source?.descriptor.slug }

        var saving: Bool { writing != nil }
        private(set) var failure: Failure?

        @ObservationIgnored private var seriesId: SeriesRecord.ID?

        @ObservationIgnored private var resolved: [String: URL] = [:]

        private let registry: Compositor.Registry
        private let assets: Compositor.Assets
        private let database: DatabaseClient

        init(
            registry: Compositor.Registry,
            assets: Compositor.Assets,
            database: DatabaseClient,
            stub: SeriesStub?,
            source: Source?
        ) {
            self.registry = registry
            self.assets = assets
            self.database = database

            self.title = stub?.title ?? ""
            self.cover = stub?.cover
            self.referer = source?.descriptor.referer
            self.source = source
        }

        func apply(_ stored: Stored) {
            seriesId = stored.series.id

            let entry = stored.entry

            title = entry.title
            cover = artwork(entry.cover, path: entry.path)

            #if DEBUG
                if let shown = entry.cover, DemoMode.hidesCover(shown),
                    let clean = stored.covers.first(where: { !DemoMode.hidesCover($0.url) })
                {
                    cover = artwork(clean.url, path: clean.path)
                }
            #endif

            synopsis = entry.synopsis?.isEmpty == false ? entry.synopsis?.toSynopsis() : nil
            authors = Self.split(entry.authors)
            classification = entry.classification

            #if DEBUG
                classification = DemoMode.visibleClassification(classification)
            #endif

            publication = entry.publication
            readCount = entry.readChapterCount
            totalCount = entry.totalChapterCount
            lastReadDate = entry.lastReadDate.known

            var listed = Self.split(entry.tags)

            #if DEBUG
                listed = DemoMode.visibleTags(listed)
            #endif

            let sorted =
                listed
                .sorted { $0.localizedStandardCompare($1) == .orderedAscending }

            if tags != sorted { tags = sorted }

            referer = stored.origins.first?.sourceReferer
            source = stored.origins.first?.sourceSlug.flatMap { registry.source(slug: $0) }

            let primary =
                stored.origins.first { $0.installed && !$0.disconnected && !$0.disabled }
                ?? stored.origins.first
            metadataFetchedDate = primary.flatMap { $0.metadataFetchedDate }.flatMap { $0.known }
            chaptersFetchedDate = primary.map(\.chaptersFetchedDate).flatMap { $0.known }

            let history = stored.history
            panelCount = history.panels
            panelChapter = history.panelChapter
            sessionCount = history.sessions
            readSeconds = history.seconds
            addedDate = stored.series.inLibrary ? stored.series.addedDate.known : nil
            firstReadDate = history.firstRead
            rereads = history.rereads

            let complete =
                entry.publication == .Completed && totalCount > 0 && readCount >= totalCount
            finishedDate = complete ? history.finished ?? lastReadDate : nil

            let mappedTitles = stored.titles.map { row in
                Title(
                    id: row.id,
                    value: row.value,
                    sourceName: name(source: row.sourceName, tracker: row.tracker),
                    sourceIcon: glyph(slug: row.sourceSlug, tracker: row.tracker),
                    isPreferred: row.isPreferred
                )
            }
            if titles != mappedTitles { titles = mappedTitles }

            #if DEBUG
                let storedCovers = stored.covers.filter { !DemoMode.hidesCover($0.url) }
            #else
                let storedCovers = stored.covers
            #endif

            let mappedCovers = storedCovers.map { row in
                Cover(
                    id: row.id,
                    url: row.url,
                    local: artwork(nil, path: row.path),
                    sourceName: name(source: row.sourceName, tracker: row.tracker),
                    sourceIcon: glyph(slug: row.sourceSlug, tracker: row.tracker),
                    sourceSlug: row.sourceSlug,
                    isPreferred: row.isPreferred
                )
            }
            if covers != mappedCovers { covers = mappedCovers }

            let mappedSynopses = stored.suppliers.compactMap { row -> Synopsis? in
                guard !row.synopsis.isEmpty else { return nil }

                return Synopsis(
                    id: row.id,
                    sourceName: name(source: row.sourceName, tracker: row.tracker),
                    sourceIcon: glyph(slug: row.sourceSlug, tracker: row.tracker),
                    text: row.synopsis,
                    isPreferred: row.isSynopsis
                )
            }
            if synopses != mappedSynopses { synopses = mappedSynopses }

            let mappedChoices = stored.suppliers.map { row in
                Metadata(
                    id: row.id,
                    sourceName: name(source: row.sourceName, tracker: row.tracker),
                    sourceIcon: glyph(slug: row.sourceSlug, tracker: row.tracker),
                    classification: row.classification,
                    publication: row.publication,
                    isClassification: row.isClassification,
                    isPublication: row.isPublication,
                    detached: row.detached
                )
            }
            if choices != mappedChoices { choices = mappedChoices }
        }

        private func icon(_ slug: String?) -> URL? {
            slug.flatMap { registry.source(slug: $0) }?.descriptor.icon
        }

        private func name(source: String?, tracker: Tracker?) -> String? {
            tracker?.name ?? source
        }

        private func glyph(slug: String?, tracker: Tracker?) -> Artwork? {
            if let tracker { return .asset(ImageResource(name: tracker.icon, bundle: .main)) }
            return icon(slug).map { .file($0) }
        }

        func clear() {
            failure = nil
        }

        func artwork(_ remote: URL?, path: String?) -> URL? {
            guard let remote else { return assets.local(for: path) }
            if let seen = resolved[remote.absoluteString] { return seen }

            let url = assets.local(for: path) ?? remote
            resolved[remote.absoluteString] = url
            return url
        }

        func prefer(cover id: Int64?) async {
            await write(.cover(id))
        }

        func prefer(title id: Int64?) async {
            await write(.title(id))
        }

        func prefer(synopsis metadataId: Int64?) async {
            await write(.synopsis(metadataId))
        }

        func prefer(classification metadataId: Int64?) async {
            await write(.classification(metadataId))
        }

        func prefer(publication metadataId: Int64?) async {
            await write(.publication(metadataId))
        }

        func recase(title id: Int64, to value: String) async {
            guard let current = titles.first(where: { $0.id == id }),
                current.value != value,
                current.value.lowercased() == value.lowercased()
            else { return }

            writing = .title(id)
            defer { writing = nil }

            do {
                try await database.writer.write { db in
                    _ =
                        try TitleRecord
                        .filter(key: id)
                        .updateAll(db, TitleRecord.Columns.value.set(to: value))
                }
            } catch {
                AppLog.shared.log("title casing update failed - \(error)", category: .details)
                failure = Failure(error, fallback: "Couldn't Adjust Capitalisation")
            }
        }

        private func write(_ preference: Preference) async {
            guard let seriesId else { return }

            writing = preference
            defer { writing = nil }

            do {
                try await database.writer.write { db in
                    _ =
                        try SeriesRecord
                        .filter(key: seriesId.rawValue)
                        .updateAll(db, preference.column.set(to: preference.id))
                }
            } catch {
                AppLog.shared.log("series preference update failed - \(error)", category: .details)
                failure = Failure(error, fallback: preference.fallback)
            }
        }
    }
}

extension DetailsComposer.Series {
    nonisolated static func split(_ value: String?) -> [String] {
        guard let value, !value.isEmpty else { return [] }
        return value.components(separatedBy: ", ").filter { !$0.isEmpty }
    }
}

extension DetailsComposer.Series {
    struct Cover: Identifiable, Hashable {
        let id: Int64
        let url: URL
        let local: URL?
        let sourceName: String?
        let sourceIcon: Artwork?
        let sourceSlug: String?
        let isPreferred: Bool

        var artwork: URL { local ?? url }
    }

    struct Title: Identifiable, Hashable {
        let id: Int64
        let value: String
        let sourceName: String?
        let sourceIcon: Artwork?
        let isPreferred: Bool
    }

    struct Synopsis: Identifiable, Hashable {
        let id: Int64
        let sourceName: String?
        let sourceIcon: Artwork?
        let text: String
        let isPreferred: Bool
    }

    struct Metadata: Identifiable, Hashable {
        let id: Int64
        let sourceName: String?
        let sourceIcon: Artwork?
        let classification: Classification
        let publication: Publication
        let isClassification: Bool
        let isPublication: Bool
        let detached: Bool
    }
}

extension DetailsComposer.Series {
    enum Preference: Hashable {
        case cover(Int64?)
        case title(Int64?)
        case synopsis(Int64?)
        case classification(Int64?)
        case publication(Int64?)

        var column: Column {
            switch self {
            case .cover: SeriesRecord.Columns.preferredCoverId
            case .title: SeriesRecord.Columns.preferredTitleId
            case .synopsis: SeriesRecord.Columns.preferredSynopsisId
            case .classification: SeriesRecord.Columns.preferredClassificationId
            case .publication: SeriesRecord.Columns.preferredPublicationId
            }
        }

        var id: Int64? {
            switch self {
            case .cover(let id), .title(let id), .synopsis(let id),
                .classification(let id), .publication(let id):
                id
            }
        }

        var fallback: String {
            switch self {
            case .cover: "Couldn't Set Cover"
            case .title: "Couldn't Set Title"
            case .synopsis: "Couldn't Set Synopsis"
            case .classification: "Couldn't Set Rating"
            case .publication: "Couldn't Set Publication"
            }
        }
    }
}
