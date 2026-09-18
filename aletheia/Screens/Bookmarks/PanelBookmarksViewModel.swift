//
//  PanelBookmarksViewModel.swift
//  aletheia
//
//  Created by Angelo Carasig on 23/8/2026.
//

import Foundation
import GRDB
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
    }

    private let database: DatabaseClient
    private let assets: Compositor.Assets

    private(set) var bookmarks: [PanelBookmarkRecord] = []
    private(set) var isLoading = false
    private(set) var failure: Failure?

    @ObservationIgnored private var stream: Task<Void, Never>?

    init(database: DatabaseClient, assets: Compositor.Assets) {
        self.database = database
        self.assets = assets
    }

    deinit {
        stream?.cancel()
    }

    func cover(for bookmark: PanelBookmarkRecord) -> URL? {
        assets.local(for: bookmark.path)
    }

    func observe() {
        guard stream == nil else { return }
        isLoading = true
        failure = nil

        stream = Task { [weak self, database] in
            let observation =
                ValueObservation
                .tracking { db in
                    try PanelBookmarkRecord
                        .order(PanelBookmarkRecord.Columns.createdDate.desc)
                        .fetchAll(db)
                }
                .removeDuplicates()

            do {
                for try await rows in observation.values(in: database.reader) {
                    guard let self, !Task.isCancelled else { break }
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

    func resolveContext(for bookmark: PanelBookmarkRecord) async -> PanelContext {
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

                let entry = try EntryView
                    .filter(EntryView.Columns.seriesId == bookmark.seriesId.rawValue)
                    .fetchOne(db)

                let series = entry.map {
                    Series(
                        id: SeriesRecord.ID(rawValue: $0.seriesId),
                        title: $0.title,
                        cover: $0.cover,
                        path: $0.path,
                        publication: $0.publication,
                        classification: $0.classification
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
                _ = try PanelBookmarkRecord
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
