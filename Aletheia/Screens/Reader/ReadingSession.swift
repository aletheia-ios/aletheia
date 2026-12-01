//
//  ReadingSession.swift
//  Aletheia
//
//  Created by Angelo Carasig on 1/12/2026.
//

import Foundation
import GRDB
import Tagged

@MainActor
final class ReadingSession {
    private let database: DatabaseClient
    private let seriesId: SeriesRecord.ID
    private let now: () -> Date

    private var start: Date?
    private var entered: [ChapterRecord.ID: Int] = [:]
    private var chaptersRead = 0

    init(database: DatabaseClient, seriesId: SeriesRecord.ID, now: @escaping () -> Date) {
        self.database = database
        self.seriesId = seriesId
        self.now = now
    }

    var isOpen: Bool { start != nil }

    func begin(mode: IncognitoMode) {
        if mode != .strict { start = now() }
    }

    func restart(from pages: [ChapterRecord.ID: Int], mode: IncognitoMode) {
        entered = pages
        chaptersRead = 0
        start = mode == .strict ? nil : now()
    }

    func enter(_ id: ChapterRecord.ID, page: Int) {
        if entered[id] == nil { entered[id] = page }
    }

    func record(
        _ chapter: ReaderChapter,
        title: String,
        mode: IncognitoMode,
        engine: ReaderEngine?
    ) async -> [SeriesTrackerRecord]? {
        let recordsActivity = mode.recordsActivity
        engine?.setEvent(recordsActivity ? .recording : nil, for: chapter.id)
        let date = now()

        do {
            let links = try await database.writer.write { [seriesId] db -> [SeriesTrackerRecord] in
                if recordsActivity {
                    var event = ReadingEventRecord(
                        kind: .chapterCompleted,
                        seriesId: seriesId,
                        seriesTitle: title,
                        chapterNumber: chapter.number,
                        occurredDate: date
                    )
                    try event.insert(db)
                }

                try SeriesRecord.markRead(seriesId, at: date, db: db)

                return try ReaderQueries.trackerLinks(series: seriesId).fetchAll(db)
            }
            chaptersRead += 1
            engine?.setEvent(recordsActivity ? .recorded : nil, for: chapter.id)
            return links
        } catch {
            engine?.setEvent(nil, for: chapter.id)
            AppLog.shared.log(
                "couldn't mark chapter \(chapter.id) read: \(error)", category: .reader)
            return nil
        }
    }

    func end(pages reached: [ChapterRecord.ID: Int], title: String, mode: IncognitoMode) async {
        guard let start else { return }
        self.start = nil

        let pages = reached.reduce(0) { sum, item in
            sum + max(0, item.value - (entered[item.key] ?? 0))
        }
        let chapters = chaptersRead
        guard pages > 0 || chapters > 0 else { return }
        let recordsActivity = mode.recordsActivity
        let end = now()

        do {
            try await database.writer.write { [seriesId] db in
                if recordsActivity {
                    var session = ReadingSessionRecord(
                        seriesId: seriesId,
                        seriesTitle: title,
                        pagesRead: pages,
                        chaptersRead: chapters,
                        startedDate: start,
                        endedDate: end
                    )
                    try session.insert(db)
                }

                try CollectionRules.reconcile(series: seriesId, in: db)
            }
        } catch {
            AppLog.shared.log(
                "failed to record reading session - \(error)", category: .reader)
        }
    }
}
