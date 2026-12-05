//
//  ReaderBookmarks.swift
//  Aletheia
//
//  Created by Angelo Carasig on 1/12/2026.
//

import Foundation
import GRDB
import Tagged
import UIKit

@MainActor
struct ReaderBookmarks {
    let database: DatabaseClient
    let assets: Compositor.Assets
    let seriesId: SeriesRecord.ID

    func save(
        _ page: ReaderPage,
        snapshot: UIImage?,
        number: Double?,
        title: String?,
        seriesTitle: String
    ) async -> ReaderViewModel.BookmarkOutcome {
        guard let number, let title, let snapshot else { return .failed }

        do {
            #if DEBUG
                try DemoMode.fault("reader-bookmark")
            #endif

            let stored = try await Task.detached(priority: .userInitiated) {
                [store = assets.store] in
                try snapshot.pngData().map {
                    try store.storeLocal($0, key: UUID().uuidString, folder: Constants.Paths.panels)
                }
            }.value
            guard let path = stored else { return .failed }

            let bookmarkId = try await database.writer.write { [seriesId] db in
                var bookmark = PanelBookmarkRecord(
                    seriesId: seriesId,
                    seriesTitle: seriesTitle,
                    chapterNumber: number,
                    chapterTitle: title,
                    index: page.index,
                    path: path
                )
                try bookmark.insert(db)
                return bookmark.id
            }
            guard let bookmarkId else { return .failed }
            return .saved(bookmarkId)
        } catch {
            AppLog.shared.log(
                "panel bookmark failed - \(error)", category: .reader)
            return .failed
        }
    }

    func setNote(_ note: String, for id: PanelBookmarkRecord.ID) async {
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        do {
            try await database.writer.write { db in
                _ =
                    try PanelBookmarkRecord
                    .filter(key: id.rawValue)
                    .updateAll(db, PanelBookmarkRecord.Columns.note.set(to: trimmed))
            }
        } catch {
            AppLog.shared.log(
                "bookmark note save failed \(id.rawValue) - \(error)", category: .reader)
        }
    }
}
