//
//  ReadingProgress.swift
//  Aletheia
//
//  Created by Angelo Carasig on 1/12/2026.
//

import Foundation
import GRDB
import Tagged

@MainActor
final class ReadingProgress {
    private let database: DatabaseClient
    private let seriesId: SeriesRecord.ID
    private let now: () -> Date

    private var reached: [ChapterRecord.ID: (page: Int, total: Int)] = [:]
    private var saved: [ChapterRecord.ID: Int] = [:]
    private var lastSave: Date?
    private var stored: [ChapterRecord.ID: Double] = [:]
    private var numbers: [ChapterRecord.ID: Double] = [:]
    private(set) var finished: Set<Double> = []

    private enum Save {
        static let throttle: TimeInterval = 3
    }

    init(database: DatabaseClient, seriesId: SeriesRecord.ID, now: @escaping () -> Date) {
        self.database = database
        self.seriesId = seriesId
        self.now = now
    }

    var chapters: [ChapterRecord.ID] { Array(reached.keys) }

    var pages: [ChapterRecord.ID: Int] { reached.mapValues(\.page) }

    func remember(_ chapters: [ReaderQueries.StoredChapter]) {
        for chapter in chapters {
            let id = ChapterRecord.ID(rawValue: chapter.id)
            stored[id] = chapter.progress
            numbers[id] = chapter.number
        }
    }

    func number(of id: ChapterRecord.ID) -> Double? {
        numbers[id]
    }

    func progress(of id: ChapterRecord.ID) -> Double? {
        stored[id]
    }

    func reach(_ id: ChapterRecord.ID, page: Int, total: Int) {
        let best = max(reached[id]?.page ?? 0, page)
        reached[id] = (best, total)
    }

    func finish(_ chapter: ReaderChapter, pages: Int) -> Bool {
        let id = ChapterRecord.ID(rawValue: chapter.id)
        let total = reached[id]?.total ?? pages
        guard total > 0 else { return false }

        reached[id] = (total - 1, total)
        finished.insert(chapter.number)
        return true
    }

    func restart() {
        saved = pages
        lastSave = nil
    }

    func save(_ id: ChapterRecord.ID, throttled: Bool, mode: IncognitoMode) async {
        guard mode.savesProgress else { return }
        guard let entry = reached[id], entry.total > 0 else { return }
        guard saved[id] != entry.page else { return }

        if throttled, let lastSave, now().timeIntervalSince(lastSave) < Save.throttle {
            return
        }

        let progress = Double(entry.page + 1) / Double(entry.total)
        guard progress > (stored[id] ?? 0) else { return }
        guard let number = numbers[id] else { return }
        let date = now()

        do {
            try await database.writer.write { [seriesId] db in
                try ChapterRecord.apply(
                    progress: progress,
                    readDate: date,
                    toNumbers: [number],
                    in: seriesId,
                    db: db
                )

                try SeriesRecord.markRead(seriesId, at: date, db: db)
            }

            saved[id] = entry.page
            stored[id] = progress
            lastSave = now()
        } catch {
            AppLog.shared.log(
                "progress save failed \(id.rawValue) - \(error)", category: .reader)
        }
    }
}
