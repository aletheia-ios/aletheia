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
    private let database: DatabaseClient
    private let assets: Compositor.Assets

    private(set) var bookmarks: [PanelBookmarkRecord] = []
    private(set) var isLoading = false

    init(database: DatabaseClient, assets: Compositor.Assets) {
        self.database = database
        self.assets = assets
    }

    func cover(for bookmark: PanelBookmarkRecord) -> URL? {
        assets.local(for: bookmark.path)
    }

    func load() async {
        isLoading = true
        defer { isLoading = false }

        bookmarks =
            (try? await database.reader.read { db in
                try PanelBookmarkRecord
                    .order(PanelBookmarkRecord.Columns.createdDate.desc)
                    .fetchAll(db)
            }) ?? []
    }

    func resolveChapter(for bookmark: PanelBookmarkRecord) async -> ChapterRecord.ID? {
        try? await database.reader.read { db in
            try BestChapterView
                .filter(Column("seriesId") == bookmark.seriesId.rawValue)
                .filter(Column("number") == bookmark.chapterNumber)
                .filter(Column("isVisible") == true)
                .order(Column("rank").asc)
                .select(Column("chapterId"), as: ChapterRecord.ID.self)
                .fetchOne(db)
        }
    }

    func setNote(_ note: String?, for id: PanelBookmarkRecord.ID) async {
        try? await database.writer.write { db in
            _ =
                try PanelBookmarkRecord
                .filter(key: id.rawValue)
                .updateAll(db, PanelBookmarkRecord.Columns.note.set(to: note))
        }
        await load()
    }

    func delete(_ bookmark: PanelBookmarkRecord) async {
        guard let id = bookmark.id else { return }

        if let url = assets.local(for: bookmark.path) {
            do {
                try FileManager.default.removeItem(at: url)
            } catch {
                AppLog.shared.log(
                    "panel bookmark file removal failed - \(error)", level: .error,
                    category: "bookmarks")
            }
        }

        try? await database.writer.write { db in
            _ = try PanelBookmarkRecord.deleteOne(db, key: id.rawValue)
        }
        await load()
    }
}
