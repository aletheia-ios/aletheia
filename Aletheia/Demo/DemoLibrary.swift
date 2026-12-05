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
    import UIKit

    enum DemoLibrary {
        static let exportFlag = "AletheiaDemoExport"
        static let restoreFlag = "AletheiaDemoRestore"
        static let privateFlag = "AletheiaDemoPrivate"
        static let orientationFlag = "AletheiaDemoOrientation"
        static let restoredFlag = "AletheiaDemoRestored"
        static let emptyFlag = "AletheiaDemoEmpty"
        static let bareFlag = "AletheiaDemoBare"
        static let trackersFlag = "AletheiaDemoTrackers"
        static let noCollectionsFlag = "AletheiaDemoNoCollections"
        static let lockFlag = "AletheiaDemoLock"
        static let lockSourceFlag = "AletheiaDemoLockSource"
        static let emptyCollectionFlag = "AletheiaDemoEmptyCollection"
        static let noSourcesFlag = "AletheiaDemoNoSources"
        static let askFlag = "AletheiaDemoAskMobileData"
        static let backupFolderFlag = "AletheiaDemoBackupFolder"
        static let unreadFlag = "AletheiaDemoUnread"
        static let claimFlag = "AletheiaDemoClaim"
        static let smartFlag = "AletheiaDemoSmart"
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
                        try await compositor.database.writer.write { db in try clearPending(in: db)
                        }
                        AppLog.shared.log("demo tracker queue cleared", category: .app)
                    } catch {
                        AppLog.shared.log(
                            "demo tracker queue clear failed - \(error)", level: .error,
                            category: .app)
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
                        .write(
                            to: DemoStore.folder.appending(path: "export.althbackup"),
                            options: .atomic)
                    AppLog.shared.log(
                        "demo export - \(backup.series.count) series", category: .app)
                } catch {
                    AppLog.shared.log(
                        "demo export failed - \(error)", level: .error, category: .app)
                }
            }

            if defaults.bool(forKey: askFlag) {
                await MainActor.run { compositor.downloads.asking = true }
            }

            guard defaults.bool(forKey: restoreFlag), !defaults.bool(forKey: restoredFlag) else {
                if defaults.bool(forKey: emptyFlag) {
                    do {
                        try await compositor.db.wipe()
                        defaults.set(false, forKey: restoredFlag)
                    } catch {
                        AppLog.shared.log(
                            "demo wipe failed - \(error)", level: .error, category: .app)
                    }
                }
                if defaults.bool(forKey: noSourcesFlag) {
                    let none = FileManager.default.temporaryDirectory
                        .appending(path: "demo-no-sources", directoryHint: .isDirectory)
                    try? FileManager.default.createDirectory(
                        at: none, withIntermediateDirectories: true)
                    await compositor.registry.reconcile(root: none)
                    compositor.registry.replace([])
                }

                await seedDownloads(compositor)
                return
            }
            do {
                try await restore(
                    compositor, privateIds: ids(defaults.string(forKey: privateFlag)) ?? [],
                    orientations: orientations(defaults.string(forKey: orientationFlag)),
                    bare: defaults.bool(forKey: bareFlag),
                    trackers: trackerStates(defaults.string(forKey: trackersFlag)))
                defaults.set(true, forKey: restoredFlag)
            } catch {
                AppLog.shared.log("demo restore failed - \(error)", level: .error, category: .app)
            }

            await seedDownloads(compositor)
        }

        private static func seedDownloads(_ compositor: Compositor) async {
            if DemoMode.holds("refresh-seed") {
                await MainActor.run { compositor.refresh.seedDemo() }
            }

            if DemoMode.holds("bookmarks-seed") {
                await seedBookmarks(compositor)
            }

            guard DemoMode.holds("downloads-seed") else { return }

            struct Seeded {
                let id: Int64
                let title: String
            }

            do {
                let rows = try await compositor.database.writer.write { db -> [Seeded] in
                    func chapters(of title: String, limit: Int) throws -> [Seeded] {
                        try Row.fetchAll(
                            db,
                            sql: """
                                SELECT c.id, c.title FROM chapter c
                                JOIN origin o ON o.id = c.originId
                                JOIN title t ON t.seriesId = o.seriesId
                                WHERE t.value = ?
                                  AND o.priority = (SELECT MIN(priority) FROM origin WHERE seriesId = o.seriesId)
                                ORDER BY c.number LIMIT ?
                                """,
                            arguments: [title, limit]
                        ).map { Seeded(id: $0["id"], title: $0["title"]) }
                    }

                    func download(_ rows: some Sequence<Seeded>) throws {
                        for row in rows {
                            let folder = Constants.Paths.downloads.appending(
                                path: "demo/demo-\(row.id)", directoryHint: .isDirectory)
                            try FileManager.default.createDirectory(
                                at: folder, withIntermediateDirectories: true)
                            try Data(repeating: 0xA5, count: 2_000_000).write(
                                to: folder.appending(path: "1.jpg"))

                            try db.execute(
                                sql: "UPDATE chapter SET path = ?, progress = 1 WHERE id = ?",
                                arguments: [Constants.Paths.relative(folder), row.id])
                        }
                    }

                    let found = try chapters(of: "Potion Witch", limit: 12)
                    try download(found.prefix(3))

                    try download(try chapters(of: "Kaiju Girl Caramelise", limit: 2))

                    return found
                }

                let queued =
                    DemoMode.holds("downloads-idle")
                    ? []
                    : rows.dropFirst(3).map {
                        (
                            id: ChapterRecord.ID(rawValue: $0.id), title: $0.title,
                            series: "Potion Witch"
                        )
                    }

                await MainActor.run {
                    compositor.downloads.seedDemo(
                        Array(queued), completed: min(3, rows.count),
                        waiting: DemoMode.holds("downloads-waiting"))
                }
            } catch {
                AppLog.shared.log(
                    "demo downloads seed failed - \(error)", level: .error, category: .app)
            }
        }

        private static func seedBookmarks(_ compositor: Compositor) async {
            do {
                try await compositor.database.writer.write { db in
                    guard try PanelBookmarkRecord.fetchCount(db) == 0,
                        let series = try Int64.fetchOne(
                            db,
                            sql: "SELECT seriesId FROM title WHERE value = 'Potion Witch' LIMIT 1")
                    else { return }

                    func panel(_ color: UIColor) throws -> String {
                        let image = UIGraphicsImageRenderer(size: CGSize(width: 600, height: 900))
                            .image {
                                color.setFill()
                                $0.fill(CGRect(x: 0, y: 0, width: 600, height: 900))
                            }
                        let url = Constants.Paths.panels.appending(path: "\(UUID().uuidString).png")
                        try FileManager.default.createDirectory(
                            at: Constants.Paths.panels, withIntermediateDirectories: true)
                        try image.pngData()?.write(to: url)
                        return Constants.Paths.relative(url)
                    }

                    let rows: [(Int64, Double, String)] = [
                        (series, 1, try panel(.systemIndigo)),
                        (series, 2, try panel(.systemTeal)),
                        (series, 1, "Panels/missing.png"),
                        (999_999, 1, try panel(.systemOrange)),
                        (series, 9_999, try panel(.systemPink)),
                    ]

                    for (offset, row) in rows.enumerated() {
                        var bookmark = PanelBookmarkRecord(
                            seriesId: SeriesRecord.ID(rawValue: row.0), seriesTitle: "Potion Witch",
                            chapterNumber: row.1, chapterTitle: "Chapter \(Int(row.1))", index: 0,
                            path: row.2)
                        bookmark.createdDate = Date.now.addingTimeInterval(-Double(offset) * 3600)
                        try bookmark.insert(db)
                    }
                }
            } catch {
                AppLog.shared.log(
                    "demo bookmarks seed failed - \(error)", level: .error, category: .app)
            }
        }

        private static let hiddenTitles: Set<String> = ["You\u{2019}re the Only One I Can See"]

        struct RestoreFailed: Error {
            let restored: Int
            let failures: Int
        }

        private static func restore(
            _ compositor: Compositor, privateIds: Set<Int64>, orientations: [Int64: Orientation],
            bare: Bool, trackers: [Tracker: TrackerState]
        ) async throws {
            var backup = try LibraryBackupCodec.decode(
                Data(contentsOf: DemoStore.folder.appending(path: "library.althbackup")))

            backup.series.removeAll { hiddenTitles.contains($0.preferredTitle) }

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

            guard summary.restoredCount + summary.disconnectedCount > 0,
                summary.failures.isEmpty || DemoMode.faults("backup-series"),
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

                if bare { try addBare(in: db) }

                if DemoMode.holds("failures-tracking") { try failSync(in: db) }

                if UserDefaults.standard.bool(forKey: noCollectionsFlag) {
                    try CollectionRecord.deleteAll(db)
                }

                if UserDefaults.standard.bool(forKey: lockFlag) {
                    let ids =
                        try SeriesTrackerRecord
                        .filter(SeriesTrackerRecord.Columns.tracker == Tracker.mangaBaka.rawValue)
                        .limit(DemoMode.holds("library-blur-all") ? Int.max : 3).fetchAll(db).map(
                            \.remoteId)
                    try addPrivate(Set(ids), in: db)
                }

                for slug in DemoMode.listed(lockSourceFlag) {
                    try SourceRecord.filter(SourceRecord.Columns.slug == slug)
                        .updateAll(db, SourceRecord.Columns.requiresFaceId.set(to: true))
                }

                if UserDefaults.standard.bool(forKey: emptyCollectionFlag) {
                    var shelf = CollectionRecord(
                        name: "Empty Shelf", requiresFaceId: false, order: 99)
                    try shelf.insert(db)
                }

                if UserDefaults.standard.bool(forKey: smartFlag) {
                    let shelves: [(String, RuleField, RuleComparator, RuleValue)] = [
                        ("Frozen Shelf", .source, .is, .reference("moe.aletheia.ghost")),
                        ("Rebuild Shelf", .status, .is, .choice(Status.reading.rawValue)),
                        ("Quiet Shelf", .title, .contains, .text("zzzzqq")),
                    ]

                    for (offset, shelf) in shelves.enumerated() {
                        var collection = CollectionRecord(
                            name: shelf.0, requiresFaceId: false, order: 90 + offset)
                        let condition = RuleCondition(
                            field: shelf.1, comparator: shelf.2, value: shelf.3)
                        collection.rule = try JSONEncoder().encode(
                            Rule.group(RuleGroup(op: .all, children: [.condition(condition)])))
                        try collection.insert(db)
                    }

                    var drift = CollectionRecord(
                        name: "Drift Shelf", requiresFaceId: false, order: 93)
                    drift.ruleEnabled = false
                    drift.rule = try JSONEncoder().encode(
                        Rule.group(
                            RuleGroup(
                                op: .all,
                                children: [
                                    .condition(
                                        RuleCondition(
                                            field: .status, comparator: .is,
                                            value: .choice(Status.reading.rawValue)))
                                ])))
                    try drift.insert(db)

                    let strays =
                        try SeriesRecord
                        .filter(
                            SeriesRecord.Columns.inLibrary == true
                                && SeriesRecord.Columns.status != Status.reading.rawValue
                        )
                        .order(SeriesRecord.Columns.id).limit(2).fetchAll(db)

                    for (offset, series) in strays.enumerated() {
                        guard let seriesId = series.id, let driftId = drift.id else { continue }

                        var member = SeriesCollectionRecord(
                            id: nil, seriesId: seriesId, collectionId: driftId, order: offset)
                        try member.insert(db)
                    }
                }

                if UserDefaults.standard.bool(forKey: claimFlag) {
                    let host = URL(string: "https://melbourne.example/")!
                    var successor = SourceRecord(
                        slug: "melbourne.example", name: "Melbourne", hash: "", baseURL: host,
                        referer: host,
                        installed: false)
                    try successor.insert(db)

                    var claim = SourceClaimRecord(
                        slug: "moe.aletheia.mangadex", claimantSlug: "melbourne.example")
                    try claim.insert(db)
                }

                if UserDefaults.standard.bool(forKey: unreadFlag) { try clearReading(in: db) }

                if DemoMode.holds("disconnect-sibling") {
                    try disconnectSibling("Albus Changes the World", in: db)
                }

                if DemoMode.holds("comments-twin-sources") { try twinSources(in: db) }

                if DemoMode.holds("details-untracked") {
                    try addUntracked("Strongest Romantic", in: db)
                }

                if DemoMode.holds("details-unclaimed") {
                    try addUntracked("Orphaned Heart", in: db)
                }

                if DemoMode.holds("tracking-waiting") {
                    for tracker in Tracker.allCases where trackers[tracker] == .absent {
                        try strand(tracker, in: db)
                    }
                }
            }

            try scrubber.save()

            switch UserDefaults.standard.string(forKey: backupFolderFlag) {
            case "YES": try stageBackups(days: [1, 3, 8])
            case "EMPTY": try stageBackups(days: [])
            case "GONE":
                try stageBackups(days: [])
                try FileManager.default.removeItem(
                    at: URL.documentsDirectory.appending(
                        path: "DemoBackups", directoryHint: .isDirectory))
            case "NO": BackupLocation.clear()
            default: break
            }

            for tracker in Tracker.allCases {
                let state = trackers[tracker] ?? .connected

                guard state != .absent else {
                    Keychain.trackers.delete(account: tracker.rawValue)
                    continue
                }

                try Keychain.trackers.save(
                    TrackerCredential(
                        accessToken: seededToken, refreshToken: nil,
                        expiresDate: state == .expired ? .now.addingTimeInterval(-86_400) : nil,
                        username: DemoTrackerService.username, avatar: nil, scoreFormat: .point10,
                        stats: nil),
                    account: tracker.rawValue)
            }

            AppLog.shared.log("demo restore -\(summary.restoredCount) series", category: .app)
        }

        enum TrackerState: String {
            case connected
            case expired
            case absent
        }

        private static func trackerStates(_ value: String?) -> [Tracker: TrackerState] {
            var states: [Tracker: TrackerState] = [:]

            for pair in (value ?? "").split(separator: ",") {
                let parts = pair.split(separator: ":").map {
                    $0.trimmingCharacters(in: .whitespaces)
                }

                guard parts.count == 2, let tracker = Tracker(rawValue: parts[0]),
                    let state = TrackerState(rawValue: parts[1])
                else {
                    AppLog.shared.log(
                        "demo tracker state ignored - \(pair)", level: .warning, category: .app)
                    continue
                }

                states[tracker] = state
            }

            return states
        }

        static func stageBackups(days: [Int]) throws {
            let folder = URL.documentsDirectory.appending(
                path: "DemoBackups", directoryHint: .isDirectory)
            let data = try Data(contentsOf: DemoStore.folder.appending(path: "library.althbackup"))

            try? FileManager.default.removeItem(at: folder)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

            for days in days {
                let date = Date.now.addingTimeInterval(-86_400 * Double(days))
                let url = folder.appending(path: Constants.Backup.automaticName(date))
                try data.write(to: url, options: .atomic)
                try FileManager.default.setAttributes(
                    [.modificationDate: date], ofItemAtPath: url.path)
            }

            try BackupLocation.choose(folder)
        }

        static func clearReading(in db: Database) throws {
            try ReadingEventRecord.deleteAll(db)
            try ReadingSessionRecord.deleteAll(db)
            try ChapterRecord.updateAll(
                db, ChapterRecord.Columns.progress.set(to: 0),
                ChapterRecord.Columns.lastReadDate.set(to: nil),
                ChapterRecord.Columns.addedDate.set(to: Date.distantPast),
                ChapterRecord.Columns.publishedDate.set(to: Date(timeIntervalSince1970: 0)))
            try SeriesRecord.updateAll(
                db, SeriesRecord.Columns.lastReadDate.set(to: Date.distantPast))
        }

        static func addBare(in db: Database) throws {
            let sourceId = try SourceRecord.filter(SourceRecord.Columns.installed == true).fetchOne(
                db)?.id

            func insert(
                _ title: String?, cover: Bool = false, connected: Bool = true,
                origin: (fetched: Bool, error: String?)? = nil
            ) throws {
                var series = SeriesRecord()
                series.inLibrary = true
                series.addedDate = .now
                try series.insert(db)

                guard let seriesId = series.id else { return }

                try SeriesLanguagePriorityRecord.seedDefaults(for: seriesId, in: db)

                if let title {
                    var record = TitleRecord(
                        id: nil, seriesId: seriesId, metadataId: nil, value: title)
                    try record.insert(db)
                }

                if cover, let url = URL(string: "https://demo.invalid/cover.jpg") {
                    var record = CoverRecord(
                        id: nil, seriesId: seriesId, metadataId: nil, url: url, path: nil)
                    try record.insert(db)
                }

                guard let origin else { return }

                var record = OriginRecord(
                    seriesId: seriesId, sourceId: connected ? sourceId : nil,
                    slug: "bare-\(seriesId.rawValue)",
                    url: "https://demo.invalid/bare-\(seriesId.rawValue)", priority: 0)
                record.chaptersFetchedDate = origin.fetched ? .now : .distantPast
                record.fetchAttemptedDate = origin.fetched ? .now : .distantPast
                record.fetchError = origin.error
                try record.insert(db)
            }

            try insert(nil)
            try insert("Unchecked Origin", cover: true, origin: (false, nil))
            try insert("Checked Empty Origin", origin: (true, nil))
            try insert("Failing Origin", origin: (true, "Timed out"))
            if DemoMode.holds("failures-two") {
                try insert("Second Failing Origin", origin: (true, "Connection reset"))
            }
            try insert("Disconnected Origin", connected: false, origin: (true, nil))
        }

        static func disconnectSibling(_ title: String, in db: Database) throws {
            try db.execute(
                sql: """
                    UPDATE origin SET sourceId = NULL WHERE id = (
                        SELECT o.id FROM origin o JOIN title t ON t.seriesId = o.seriesId
                        WHERE t.value = ? ORDER BY o.priority DESC LIMIT 1)
                    """,
                arguments: [title])
        }

        static func addUntracked(_ title: String, in db: Database) throws {
            var series = SeriesRecord()
            series.inLibrary = true
            series.addedDate = .now
            try series.insert(db)

            guard let seriesId = series.id else { return }

            try SeriesLanguagePriorityRecord.seedDefaults(for: seriesId, in: db)

            var record = TitleRecord(id: nil, seriesId: seriesId, metadataId: nil, value: title)
            try record.insert(db)
        }

        static func strand(_ tracker: Tracker, in db: Database) throws {
            guard
                var link =
                    try SeriesTrackerRecord
                    .filter(SeriesTrackerRecord.Columns.tracker == tracker.rawValue)
                    .order(SeriesTrackerRecord.Columns.id).fetchOne(db)
            else { return }

            link.pendingProgress = link.remoteProgress + 1
            try link.update(db)
        }

        static func failSync(in db: Database) throws {
            let links = try SeriesTrackerRecord.order(SeriesTrackerRecord.Columns.id).limit(2)
                .fetchAll(db)

            for var link in links {
                link.syncError = "The tracker didn't respond"
                link.attemptedDate = .now
                try link.update(db)
            }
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
                    [.day], from: calendar.startOfDay(for: newest),
                    to: calendar.startOfDay(for: now)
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
                if series.lastReadDate != .distantPast {
                    series.lastReadDate = moved(series.lastReadDate)
                }
                if series.addedDate != .distantPast { series.addedDate = moved(series.addedDate) }
                if series.updatedDate != .distantPast {
                    series.updatedDate = moved(series.updatedDate)
                }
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
            if let existing =
                try CollectionRecord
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
                let parts = pair.split(separator: ":").map {
                    $0.trimmingCharacters(in: .whitespaces)
                }
                guard parts.count == 2, let id = Int64(parts[0]),
                    let orientation = Orientation(rawValue: parts[1])
                else {
                    AppLog.shared.log(
                        "demo orientation ignored - \(pair)", level: .warning, category: .app)
                    continue
                }
                parsed[id] = orientation
            }
            return parsed
        }

        private static func ids(_ value: String?) -> Set<Int64>? {
            guard let value, !value.isEmpty else { return nil }
            return Set(
                value.split(separator: ",").compactMap {
                    Int64($0.trimmingCharacters(in: .whitespaces))
                })
        }
    }
#endif
