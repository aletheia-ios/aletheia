//
//  PanelBookmarksViewModel.swift
//  Aletheia
//
//  Created by Angelo Carasig on 23/8/2026.
//

import Foundation
import GRDB
import ImageIO
import Observation
import Tagged

@MainActor
@Observable
final class PanelBookmarksViewModel {
    struct PanelContext: Sendable {
        let chapterId: ChapterRecord.ID?
        let series: Series?
    }

    struct Series: Sendable {
        let id: SeriesRecord.ID
        let title: String
        let cover: URL?
        let path: String?
        let publication: Publication?
        let classification: Classification?
        var sourceId: Int64? = nil
    }

    private let database: DatabaseClient
    private let assets: Compositor.Assets
    private let seriesId: SeriesRecord.ID?

    private(set) var bookmarks: [PanelBookmarkRecord] = []
    private(set) var aspects: [PanelBookmarkRecord.ID: CGFloat] = [:]
    private(set) var blurred: Set<Int64> = []
    private(set) var isLoading = false
    private(set) var failure: Failure?

    @ObservationIgnored private var stream: Task<Void, Never>?

    private struct Wall: Equatable, Sendable {
        let rows: [PanelBookmarkRecord]
        var blurred: Set<Int64> = []
    }

    func isBlurred(_ bookmark: PanelBookmarkRecord) -> Bool {
        #if DEBUG
            if DemoMode.holds("bookmarks-blurred") { return true }
        #endif

        return blurred.contains(bookmark.seriesId.rawValue)
    }

    init(database: DatabaseClient, assets: Compositor.Assets, seriesId: SeriesRecord.ID? = nil) {
        self.database = database
        self.assets = assets
        self.seriesId = seriesId
    }

    deinit {
        stream?.cancel()
    }

    func cover(for bookmark: PanelBookmarkRecord) -> URL? {
        assets.local(for: bookmark.path)
    }

    func aspect(for bookmark: PanelBookmarkRecord) -> CGFloat? {
        bookmark.id.flatMap { aspects[$0] }
    }

    func observe() {
        guard stream == nil else { return }
        isLoading = true
        failure = nil

        #if DEBUG
            if DemoMode.holds("bookmarks") { return }
        #endif

        stream = Task { [weak self, database, assets, seriesId] in
            let observation =
                ValueObservation
                .tracking { db in
                    #if DEBUG
                        try DemoMode.fault("bookmarks")
                    #endif

                    var request = PanelBookmarkRecord.order(
                        PanelBookmarkRecord.Columns.createdDate.desc)
                    if let seriesId {
                        request = request.filter(
                            PanelBookmarkRecord.Columns.seriesId == seriesId.rawValue)
                        return Wall(rows: try request.fetchAll(db))
                    }

                    let activity = try VisibilityGate.resolve(in: db).activity
                    let hidden = activity.filter { $0.value == .hidden }.map(\.key)
                    request = request.filter(!hidden.contains(PanelBookmarkRecord.Columns.seriesId))
                    return Wall(
                        rows: try request.fetchAll(db),
                        blurred: Set(activity.filter { $0.value == .blurred }.keys))
                }
                .removeDuplicates()

            do {
                for try await wall in observation.values(in: database.reader) {
                    let rows = wall.rows
                    let aspects = await Self.aspects(
                        of: rows, known: self?.aspects ?? [:], assets: assets)
                    guard let self, !Task.isCancelled else { break }
                    self.aspects = aspects
                    self.blurred = wall.blurred
                    self.bookmarks = rows
                    self.isLoading = false
                    self.failure = nil
                }
            } catch {
                guard let self, !Task.isCancelled else { return }
                self.isLoading = false
                self.failure = Failure(error, fallback: "Couldn't Load Panels")
                self.stream = nil
                AppLog.shared.log(
                    "panel bookmark observation failed - \(error)", level: .error,
                    category: .reader)
            }
        }
    }

    func retry() {
        stream?.cancel()
        stream = nil
        observe()
    }

    nonisolated static let readingOrderSlack: CGFloat = 0.1

    nonisolated static func columns(
        _ bookmarks: [PanelBookmarkRecord],
        count: Int,
        aspect: (PanelBookmarkRecord) -> CGFloat
    ) -> [[PanelBookmarkRecord]] {
        var columns = Array(repeating: [PanelBookmarkRecord](), count: count)
        var heights = Array(repeating: CGFloat.zero, count: count)

        for bookmark in bookmarks {
            let lowest = heights.min() ?? 0
            let target = heights.firstIndex { $0 <= lowest + readingOrderSlack } ?? 0
            columns[target].append(bookmark)
            heights[target] += 1 / max(aspect(bookmark), .ulpOfOne)
        }
        return columns
    }

    @concurrent
    private static func aspects(
        of bookmarks: [PanelBookmarkRecord],
        known: [PanelBookmarkRecord.ID: CGFloat],
        assets: Compositor.Assets
    ) async -> [PanelBookmarkRecord.ID: CGFloat] {
        var aspects: [PanelBookmarkRecord.ID: CGFloat] = [:]

        for bookmark in bookmarks {
            if let id = bookmark.id, let aspect = known[id] {
                aspects[id] = aspect
                continue
            }
            guard let id = bookmark.id,
                let url = assets.local(for: bookmark.path),
                let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil)
                    as? [CFString: Any],
                let width = properties[kCGImagePropertyPixelWidth] as? Double,
                let height = properties[kCGImagePropertyPixelHeight] as? Double,
                height > 0
            else { continue }

            aspects[id] = width / height
        }
        return aspects
    }

    func resolveContext(for bookmark: PanelBookmarkRecord) async -> PanelContext {
        #if DEBUG
            try? await DemoMode.park("bookmarks-context")
        #endif

        do {
            return try await database.reader.read { db in
                let chapterId =
                    try BestChapterView
                    .filter(Column("seriesId") == bookmark.seriesId.rawValue)
                    .filter(Column("number") == bookmark.chapterNumber)
                    .filter(Column("isVisible") == true)
                    .order(Column("rank").asc)
                    .select(Column("chapterId"), as: ChapterRecord.ID.self)
                    .fetchOne(db)

                let entry =
                    try EntryView
                    .filter(EntryView.Columns.seriesId == bookmark.seriesId.rawValue)
                    .fetchOne(db)

                let series = entry.map {
                    Series(
                        id: SeriesRecord.ID(rawValue: $0.seriesId),
                        title: $0.title,
                        cover: $0.cover,
                        path: $0.path,
                        publication: $0.publication,
                        classification: $0.classification,
                        sourceId: $0.sourceId
                    )
                }

                return PanelContext(chapterId: chapterId, series: series)
            }
        } catch {
            AppLog.shared.log(
                "panel bookmark context lookup failed - \(error)", level: .error,
                category: .reader)
            return PanelContext(chapterId: nil, series: nil)
        }
    }

    func setNote(_ note: String?, for id: PanelBookmarkRecord.ID) async {
        do {
            try await database.writer.write { db in
                _ =
                    try PanelBookmarkRecord
                    .filter(key: id.rawValue)
                    .updateAll(db, PanelBookmarkRecord.Columns.note.set(to: note))
            }
        } catch {
            AppLog.shared.log("panel \(id.rawValue) note save failed - \(error)", category: .reader)
        }
    }

    func delete(_ bookmark: PanelBookmarkRecord) async {
        guard let id = bookmark.id else { return }

        if let url = assets.local(for: bookmark.path) {
            do {
                try FileManager.default.removeItem(at: url)
            } catch {
                AppLog.shared.log(
                    "panel bookmark file removal failed - \(error)", level: .error,
                    category: .reader)
            }
        }

        do {
            try await database.writer.write { db in
                _ = try PanelBookmarkRecord.deleteOne(db, key: id.rawValue)
            }
        } catch {
            AppLog.shared.log("panel \(id.rawValue) removal failed - \(error)", category: .reader)
        }
    }
}
