//
//  ReaderSources.swift
//  Aletheia
//
//  Created by Angelo Carasig on 1/12/2026.
//

import Foundation
import GRDB
import Observation
import Tagged

@MainActor
@Observable
final class ReaderSources {
    private let database: DatabaseClient
    private let registry: Compositor.Registry
    private let seriesId: SeriesRecord.ID

    let fill = ChapterFill()

    private(set) var slots: [ChapterSlot] = []
    private(set) var isLoadingSlots = false
    private(set) var fills: [ReaderChapter.ID: ChapterRecord.ID] = [:]
    private var icons: [ReaderChapter.ID: URL] = [:]

    @ObservationIgnored private(set) var names: [String] = []

    init(database: DatabaseClient, registry: Compositor.Registry, seriesId: SeriesRecord.ID) {
        self.database = database
        self.registry = registry
        self.seriesId = seriesId
    }

    func remember(_ chapters: [ReaderQueries.StoredChapter]) {
        names =
            chapters
            .compactMap(\.sourceSlug)
            .reduce(into: [String]()) { names, slug in
                guard let name = registry.source(slug: slug)?.descriptor.name,
                    !names.contains(name)
                else { return }
                names.append(name)
            }

        for chapter in chapters {
            icons[chapter.id] =
                chapter.sourceSlug
                .flatMap { registry.source(slug: $0) }?
                .descriptor.icon
        }
    }

    func icon(for chapter: ReaderChapter.ID?) -> URL? {
        chapter.flatMap { icons[$0] }
    }

    func slot(for number: Double?) -> ChapterSlot? {
        guard let number else { return nil }
        return slots.first { $0.number == number }
    }

    func activeRow(for chapter: ReaderChapter.ID) -> ChapterRecord.ID {
        ChapterFill.row(fills[chapter], for: chapter)
    }

    func swap(to option: ChapterSlot.Option, for chapter: ReaderChapter.ID) async -> Bool {
        guard option.id != activeRow(for: chapter) else { return false }

        await fill.set(option.id, for: chapter)
        fills[chapter] = ChapterFill.normalised(option.id, for: chapter)
        icons[chapter] = option.sourceIcon
        return true
    }

    func loadSlots(after prepare: () async -> Void) async {
        guard !isLoadingSlots else { return }
        isLoadingSlots = true
        defer { isLoadingSlots = false }

        await prepare()

        do {
            #if DEBUG
                try await DemoMode.park("reader-chapters")
            #endif

            let rows = try await database.reader.read { [seriesId] db in
                try ReaderQueries.slotRows(for: seriesId, in: db)
            }
            slots = ChapterSlot.group(rows) { [registry] slug in
                registry.source(slug: slug)?.descriptor.icon
            }

            #if DEBUG
                if DemoMode.holds("reader-slots-empty") { slots = [] }
            #endif
        } catch {
            AppLog.shared.log(
                "chapter list load failed \(seriesId.rawValue) - \(error)", category: .reader)
        }
    }

    // MARK: Comments

    func supportsComments(slug: String) -> Bool {
        #if DEBUG
            if DemoMode.holds("comments-unsupported") { return false }

            if DemoComments.isOn { return true }
        #endif

        return registry.source(slug: slug)?.capabilities.contains(.comments) == true
    }

    func comments(
        for option: ChapterSlot.Option,
        next: CommentPage.Token?
    ) async throws -> CommentPage {
        #if DEBUG
            try await DemoMode.park("reader-comments")
            try DemoMode.fault("reader-comments")
            if DemoComments.isOn { return DemoComments.page() }
        #endif

        guard let source = commenting(option.sourceSlug) else {
            throw ReaderError.unavailable(option.id.rawValue)
        }

        return try await source.comments(
            seriesSlug: option.seriesSlug,
            chapterSlug: option.chapterSlug,
            next: next
        )
    }

    func replies(
        for option: ChapterSlot.Option,
        commentId: String
    ) async throws -> [Comment] {
        #if DEBUG
            if DemoComments.isOn { return DemoComments.replies(for: commentId) }
        #endif

        guard let source = commenting(option.sourceSlug) else {
            throw ReaderError.unavailable(option.id.rawValue)
        }

        return try await source.replies(for: commentId)
    }

    private func commenting(_ slug: String?) -> (any CommentingSource)? {
        guard let slug, let source = registry.source(slug: slug),
            source.capabilities.contains(.comments)
        else { return nil }
        return source as? any CommentingSource
    }
}
