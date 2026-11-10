//
//  DemoLibrary.swift
//  Aletheia
//
//  Created by Angelo Carasig on 20/10/2026.
//

#if DEBUG
import Foundation
import GRDB
import Tagged

enum DemoLibrary {
    static let exportFlag = "AletheiaDemoExport"
    static let restoreFlag = "AletheiaDemoRestore"
    static let privateFlag = "AletheiaDemoPrivate"
    static let orientationFlag = "AletheiaDemoOrientation"
    static let restoredFlag = "AletheiaDemoRestored"
    static let privateName = "Private"
    static let seededToken = "demo"

    static func prepare(_ compositor: Compositor, defaults: UserDefaults = .standard) async {
        guard DemoStore.shared != nil else {
            let seeded = Keychain.trackers.accounts().filter {
                (try? Keychain.trackers.load(TrackerCredential.self, account: $0))?.accessToken
                    == seededToken
            }
            if defaults.bool(forKey: restoredFlag) {
                Keychain.trackers.deleteAll()
                defaults.set(false, forKey: restoredFlag)
                AppLog.shared.log("demo tracker tokens cleared", category: .app)
            } else {
                for account in seeded { Keychain.trackers.delete(account: account) }
            }
            if !seeded.isEmpty {
                do {
                    try await compositor.database.writer.write { db in try clearPending(in: db) }
                    AppLog.shared.log("demo tracker queue cleared", category: .app)
                } catch {
                    AppLog.shared.log(
                        "demo tracker queue clear failed - \(error)", level: .error, category: .app)
                }
            }
            return
        }
        if let ids = ids(defaults.string(forKey: exportFlag)) {
            do {
                let backup = try await LibraryBackupBuilder.build(
                    database: compositor.database, only: ids)
                try FileManager.default.createDirectory(
                    at: DemoStore.folder, withIntermediateDirectories: true)
                try LibraryBackupCodec.encode(backup)
                    .write(to: DemoStore.folder.appending(path: "export.althbackup"), options: .atomic)
                AppLog.shared.log(
                    "demo export - \(backup.series.count) series", category: .app)
            } catch {
                AppLog.shared.log("demo export failed - \(error)", level: .error, category: .app)
            }
        }

        guard defaults.bool(forKey: restoreFlag), !defaults.bool(forKey: restoredFlag) else {
            return
        }
        do {
            try await restore(
                compositor, privateIds: ids(defaults.string(forKey: privateFlag)) ?? [],
                orientations: orientations(defaults.string(forKey: orientationFlag)))
            defaults.set(true, forKey: restoredFlag)
        } catch {
            AppLog.shared.log("demo restore failed - \(error)", level: .error, category: .app)
        }
    }

    struct RestoreFailed: Error {
        let restored: Int
        let failures: Int
    }

    private static func restore(
        _ compositor: Compositor, privateIds: Set<Int64>, orientations: [Int64: Orientation]
    ) async throws {
        let backup = try LibraryBackupCodec.decode(
            Data(contentsOf: DemoStore.folder.appending(path: "library.althbackup")))

        let kept = Keychain.sources.accounts().compactMap { slug in
            (try? Keychain.sources.load(SourceCredential.self, account: slug)).flatMap { $0 }
                .map { (slug, $0) }
        }

        let summary = await LibraryBackupRestorer.restore(
            backup, database: compositor.database, registry: compositor.registry,
            persistence: compositor.db)
        for (slug, credential) in kept { try? Keychain.sources.save(credential, account: slug) }

        for failure in summary.failures {
            AppLog.shared.log(
                "demo restore failure - \(failure.title): \(failure.reason)", level: .error,
                category: .app)
        }
        for source in summary.missingSources {
            AppLog.shared.log(
                "demo restore missing source - \(source.slug)", level: .error, category: .app)
        }
        guard summary.restoredCount + summary.disconnectedCount > 0, summary.failures.isEmpty,
            summary.missingSources.isEmpty
        else {
            throw RestoreFailed(
                restored: summary.restoredCount + summary.disconnectedCount,
                failures: summary.failures.count)
        }

        let scrubber = DemoScripts.shared?.scrubber ?? DemoScrubber(root: DemoStore.folder)
        try await compositor.database.writer.write { db in
            try shift(in: db, now: .now)
            try scrubScanlators(in: db, with: scrubber)
            try addPrivate(privateIds, in: db)
            try orient(orientations, in: db)
        }
        try scrubber.save()

        for tracker in Tracker.allCases {
            try Keychain.trackers.save(
                TrackerCredential(
                    accessToken: seededToken, refreshToken: nil, expiresDate: nil,
                    username: DemoTrackerService.username, avatar: nil, scoreFormat: .point10,
                    stats: nil),
                account: tracker.rawValue)
        }
        AppLog.shared.log("demo restore - \(summary.restoredCount) series", category: .app)
    }

    static func clearPending(in db: Database) throws {
        try SeriesTrackerRecord.updateAll(
            db, SeriesTrackerRecord.Columns.pendingProgress.set(to: nil),
            SeriesTrackerRecord.Columns.pendingStatus.set(to: nil))
    }

    static func shift(in db: Database, now: Date) throws {
        let newest = try ReadingEventRecord.fetchAll(db).map(\.occurredDate).max()
        guard let newest else { return }
        let calendar = Calendar.current
        let days =
            calendar.dateComponents(
                [.day], from: calendar.startOfDay(for: newest), to: calendar.startOfDay(for: now)
            ).day ?? 0
        guard days != 0 else { return }
        func moved(_ date: Date) -> Date {
            min(calendar.date(byAdding: .day, value: days, to: date) ?? date, now)
        }

        for var event in try ReadingEventRecord.fetchAll(db) {
            event.occurredDate = moved(event.occurredDate)
            event.localDayKey = event.occurredDate.localDayKey
            try event.update(db)
        }
        for var session in try ReadingSessionRecord.fetchAll(db) {
            session.startedDate = moved(session.startedDate)
            session.endedDate = moved(session.endedDate)
            session.localDayKey = session.endedDate.localDayKey
            try session.update(db)
        }
        for var event in try SeriesEventRecord.fetchAll(db) {
            event.occurredDate = moved(event.occurredDate)
            event.localDayKey = event.occurredDate.localDayKey
            try event.update(db)
        }
        for var series in try SeriesRecord.fetchAll(db) {
            if series.lastReadDate != .distantPast { series.lastReadDate = moved(series.lastReadDate) }
            if series.addedDate != .distantPast { series.addedDate = moved(series.addedDate) }
            if series.updatedDate != .distantPast { series.updatedDate = moved(series.updatedDate) }
            try series.update(db)
        }
        for var chapter in try ChapterRecord.fetchAll(db) {
            if let read = chapter.lastReadDate, read != .distantPast {
                chapter.lastReadDate = moved(read)
            }
            if chapter.publishedDate != .distantPast {
                chapter.publishedDate = moved(chapter.publishedDate)
            }
            try chapter.update(db)
        }
    }

    static func scrubScanlators(in db: Database, with scrubber: DemoScrubber) throws {
        let rows = try ScanlatorRecord.fetchAll(db).filter { !$0.name.isEmpty }
        for var scanlator in rows {
            scanlator.name = "\u{1}demo-\(scanlator.id!.rawValue)"
            try scanlator.update(db)
        }
        for var scanlator in rows {
            scanlator.name = scrubber.group(scanlator.name)
            try scanlator.update(db)
        }
    }

    static func addPrivate(_ mangaBakaIds: Set<Int64>, in db: Database) throws {
        guard !mangaBakaIds.isEmpty else { return }
        let members =
            try SeriesTrackerRecord
            .filter(SeriesTrackerRecord.Columns.tracker == Tracker.mangaBaka.rawValue)
            .filter(mangaBakaIds.contains(SeriesTrackerRecord.Columns.remoteId))
            .fetchAll(db)
            .map(\.seriesId)
        var collection: CollectionRecord
        if let existing = try CollectionRecord
            .filter(CollectionRecord.Columns.name == privateName).fetchOne(db)
        {
            collection = existing
            collection.requiresFaceId = true
            try collection.update(db)
        } else {
            let next =
                try CollectionRecord
                .select(max(CollectionRecord.Columns.order), as: Int.self)
                .fetchOne(db) ?? nil
            collection = CollectionRecord(
                name: privateName, requiresFaceId: true, order: (next ?? -1) + 1)
            try collection.insert(db)
        }
        let collectionId = collection.id!
        let present = Set(
            try SeriesCollectionRecord
                .filter(SeriesCollectionRecord.Columns.collectionId == collectionId)
                .fetchAll(db).map(\.seriesId))
        let highest =
            try SeriesCollectionRecord
            .filter(SeriesCollectionRecord.Columns.collectionId == collectionId)
            .select(max(SeriesCollectionRecord.Columns.order), as: Int.self)
            .fetchOne(db) ?? nil
        for (offset, seriesId) in members.filter({ !present.contains($0) }).enumerated() {
            var link = SeriesCollectionRecord(
                id: nil, seriesId: seriesId, collectionId: collectionId,
                order: (highest ?? -1) + 1 + offset)
            try link.insert(db)
        }
    }

    static func orient(_ orientations: [Int64: Orientation], in db: Database) throws {
        for (mangaBakaId, orientation) in orientations {
            let seriesIds =
                try SeriesTrackerRecord
                .filter(SeriesTrackerRecord.Columns.tracker == Tracker.mangaBaka.rawValue)
                .filter(SeriesTrackerRecord.Columns.remoteId == mangaBakaId)
                .fetchAll(db)
                .map(\.seriesId)
            try SeriesRecord
                .filter(seriesIds.contains(SeriesRecord.Columns.id))
                .updateAll(db, SeriesRecord.Columns.orientation.set(to: orientation.rawValue))
        }
    }

    private static func orientations(_ value: String?) -> [Int64: Orientation] {
        guard let value, !value.isEmpty else { return [:] }
        var parsed: [Int64: Orientation] = [:]
        for pair in value.split(separator: ",") {
            let parts = pair.split(separator: ":").map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count == 2, let id = Int64(parts[0]), let orientation = Orientation(rawValue: parts[1])
            else {
                AppLog.shared.log("demo orientation ignored - \(pair)", level: .warning, category: .app)
                continue
            }
            parsed[id] = orientation
        }
        return parsed
    }

    private static func ids(_ value: String?) -> Set<Int64>? {
        guard let value, !value.isEmpty else { return nil }
        return Set(value.split(separator: ",").compactMap { Int64($0.trimmingCharacters(in: .whitespaces)) })
    }
}
#endif
