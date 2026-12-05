//
//  Compositor+Backups.swift
//  Aletheia
//
//  Created by Angelo Carasig on 4/9/2026.
//

import BackgroundTasks
import Foundation
import Observation

extension Compositor {
    @MainActor
    @Observable
    final class Backups {
        private let database: DatabaseClient
        private let log: AppLog

        private(set) var isRunning = false
        private(set) var failure: String?

        private(set) var interval: AutoBackupInterval = Backups.storedInterval
        private(set) var ranDate: Date? = Backups.storedRanDate
        private(set) var hasFolder: Bool = BackupLocation.isChosen

        nonisolated init(database: DatabaseClient, log: AppLog = .shared) {
            self.database = database
            self.log = log
        }

        func refresh() {
            interval = Self.storedInterval
            ranDate = Self.storedRanDate
            hasFolder = BackupLocation.isChosen
        }

        nonisolated private static var storedInterval: AutoBackupInterval {
            AutoBackupInterval(
                rawValue: UserDefaults.standard.string(forKey: Preferences.Key.autoBackupInterval)
                    ?? ""
            ) ?? Preferences.Default.autoBackupInterval
        }

        nonisolated private static var storedRanDate: Date? {
            UserDefaults.standard.object(forKey: Preferences.Key.autoBackupRanDate) as? Date
        }

        private var anchorDate: Date? {
            guard interval.step != nil, hasFolder else { return nil }
            return Calendar.current.startOfDay(for: ranDate ?? .now)
        }

        var dueDate: Date? {
            guard let step = interval.step, let anchor = anchorDate else { return nil }
            return Calendar.current.date(byAdding: step.component, value: step.value, to: anchor)
        }

        var isOverdue: Bool {
            guard let due = dueDate else { return false }
            return due <= .now
        }

        var nextDate: Date? { dueDate }

        var progress: Double? {
            guard let step = interval.progressStep,
                let anchor = anchorDate,
                let due = dueDate
            else { return nil }

            guard !isOverdue else { return 1 }

            let calendar = Calendar.current
            let total = calendar.dateComponents([step], from: anchor, to: due).value(for: step) ?? 0
            guard total > 0 else { return 1 }

            let elapsed =
                calendar.dateComponents([step], from: anchor, to: .now).value(for: step) ?? 0
            return min(max(Double(elapsed) / Double(total), 0), 1)
        }

        // MARK: Running

        func run(debug: Bool = false) async {
            guard !isRunning else { return }
            isRunning = true
            defer { isRunning = false }

            do {
                let backup = try await LibraryBackupBuilder.build(database: database)
                let data = try await LibraryBackupCodec.encodeOffMain(backup)

                try BackupLocation.withFolder { folder in
                    let url = folder.appending(
                        path: Constants.Backup.automaticName(debug: debug))
                    try data.write(to: url, options: .atomic)
                    prune(in: folder)
                }

                UserDefaults.standard.set(Date.now, forKey: Preferences.Key.autoBackupRanDate)
                refresh()
                failure = nil
                log.log(
                    debug ? "debug backup written" : "automatic backup written",
                    category: .backup)
            } catch BackupLocation.Failure.unset {
                failure = "No backup folder is set."
                log.log("automatic backup skipped - no folder", level: .warning, category: .backup)
            } catch BackupLocation.Failure.unreachable {
                failure = "Backup folder can't be reached."
                log.log(
                    "automatic backup failed - folder unreachable", level: .warning,
                    category: .backup)
            } catch {
                failure = Failure(error, fallback: "Couldn't Back Up").sentence
                log.log("automatic backup failed - \(error)", level: .error, category: .backup)
            }

            schedule()
        }

        private func prune(in folder: URL) {
            let keep = max(
                1,
                UserDefaults.standard.object(forKey: Preferences.Key.autoBackupKeep) as? Int
                    ?? Preferences.Default.autoBackupKeep
            )

            let files =
                ((try? FileManager.default.contentsOfDirectory(
                    at: folder,
                    includingPropertiesForKeys: [.contentModificationDateKey],
                    options: [.skipsHiddenFiles]
                )) ?? [])
                .filter { Constants.Backup.isAutomatic($0) }
                .sorted { left, right in
                    let l =
                        (try? left.resourceValues(forKeys: [.contentModificationDateKey]))?
                        .contentModificationDate ?? .distantPast
                    let r =
                        (try? right.resourceValues(forKeys: [.contentModificationDateKey]))?
                        .contentModificationDate ?? .distantPast
                    return l > r
                }

            guard files.count > keep else { return }

            let failures = AppLog.Failures()
            var removed = 0
            for url in files.dropFirst(keep) {
                do {
                    try FileManager.default.removeItem(at: url)
                    removed += 1
                } catch {
                    failures.record("backup removal failed - \(error)", category: .backup, log: log)
                }
            }
            failures.finish(category: .backup, log: log)
            log.log("pruned \(removed) old backup(s), \(failures.count) failed", category: .backup)
        }

        // MARK: Scheduling

        func schedule(asap: Bool = false) {
            refresh()

            #if targetEnvironment(simulator)
                log.log(
                    "scheduled backup skipped (simulator)",
                    category: .backup)
            #else
                BGTaskScheduler.shared.cancel(
                    taskRequestWithIdentifier: Constants.Tasks.scheduledBackup)

                guard let due = dueDate else {
                    log.log(
                        "scheduled backup cancelled, auto backups off",
                        category: .backup)
                    return
                }

                let request = BGProcessingTaskRequest(identifier: Constants.Tasks.scheduledBackup)
                request.requiresNetworkConnectivity = true
                request.requiresExternalPower = false
                request.earliestBeginDate = asap ? nil : due

                do {
                    try BGTaskScheduler.shared.submit(request)
                    log.log(
                        "scheduled backup armed - \(request.earliestBeginDate.map { "after \($0.formatted())" } ?? "asap")",
                        category: .backup
                    )
                } catch {
                    log.log("scheduled backup not accepted - \(error)", category: .backup)
                }
            #endif
        }

        func catchUp() {
            guard let due = dueDate, !isRunning, Date.now >= due else { return }

            log.log(
                "backup overdue since \(due.formatted()), running", category: .backup)
            Task { await run() }
        }

        func adopt(_ task: BGTask) {
            log.log("scheduled backup fired", category: .backup)

            let work = Task { @MainActor [weak self] in
                await self?.run()
                task.setTaskCompleted(success: self?.failure == nil)
            }

            task.expirationHandler = { work.cancel() }
        }
    }
}
