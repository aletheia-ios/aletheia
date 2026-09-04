//
//  Compositor+Backups.swift
//  aletheia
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

        nonisolated init(database: DatabaseClient, log: AppLog = .shared) {
            self.database = database
            self.log = log
        }

        var interval: AutoBackupInterval {
            AutoBackupInterval(
                rawValue: UserDefaults.standard.string(forKey: Preferences.Key.autoBackupInterval)
                    ?? ""
            ) ?? Preferences.Default.autoBackupInterval
        }

        var ranDate: Date? {
            UserDefaults.standard.object(forKey: Preferences.Key.autoBackupRanDate) as? Date
        }

        var dueDate: Date? {
            guard let step = interval.step, BackupLocation.isChosen else { return nil }

            let calendar = Calendar.current
            let anchor = calendar.startOfDay(for: ranDate ?? .now)
            return calendar.date(byAdding: step.component, value: step.value, to: anchor)
        }

        var nextDate: Date? {
            guard let due = dueDate else { return nil }
            guard due <= .now else { return due }

            let calendar = Calendar.current
            return calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: .now))
        }

        var progress: Double? {
            guard let next = nextDate else { return nil }

            let from = ranDate ?? Calendar.current.startOfDay(for: .now)
            let span = next.timeIntervalSince(from)
            guard span > 0 else { return 1 }

            return min(max(Date.now.timeIntervalSince(from) / span, 0), 1)
        }

        // MARK: Running

        func run(debug: Bool = false) async {
            guard !isRunning else { return }
            isRunning = true
            defer { isRunning = false }

            do {
                let backup = try await LibraryBackupBuilder.build(database: database)
                let data = try LibraryBackupCodec.encode(backup)

                try BackupLocation.withFolder { folder in
                    let url = folder.appending(
                        path: Constants.Backup.automaticName(debug: debug))
                    try data.write(to: url, options: .atomic)
                    prune(in: folder)
                }

                UserDefaults.standard.set(Date.now, forKey: Preferences.Key.autoBackupRanDate)
                failure = nil
                log.log(
                    debug ? "debug backup written" : "automatic backup written",
                    category: "backup")
            } catch BackupLocation.Failure.unset {
                failure = "No backup folder is set."
                log.log("automatic backup skipped - no folder", level: .warning, category: "backup")
            } catch BackupLocation.Failure.unreachable {
                failure = "Backup folder can't be reached."
                log.log(
                    "automatic backup failed - folder unreachable", level: .error,
                    category: "backup")
            } catch {
                failure = Failure(error, fallback: "Couldn't Back Up").message
                log.log("automatic backup failed - \(error)", level: .error, category: "backup")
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
                    let l = (try? left.resourceValues(forKeys: [.contentModificationDateKey]))?
                        .contentModificationDate ?? .distantPast
                    let r = (try? right.resourceValues(forKeys: [.contentModificationDateKey]))?
                        .contentModificationDate ?? .distantPast
                    return l > r
                }

            guard files.count > keep else { return }

            for url in files.dropFirst(keep) {
                try? FileManager.default.removeItem(at: url)
                log.log("pruned \(url.lastPathComponent)", category: "backup")
            }
        }

        // MARK: Scheduling

        func schedule(asap: Bool = false) {
            #if targetEnvironment(simulator)
                log.log(
                    "scheduled backup skipped (simulator)",
                    category: "backup")
            #else
                BGTaskScheduler.shared.cancel(
                    taskRequestWithIdentifier: Constants.Tasks.scheduledBackup)

                guard let due = dueDate else {
                    log.log(
                        "scheduled backup cancelled, auto backups off",
                        category: "backup")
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
                        category: "backup"
                    )
                } catch {
                    log.log("scheduled backup not accepted - \(error)", category: "backup")
                }
            #endif
        }

        func catchUp() {
            guard let due = dueDate, !isRunning, Date.now >= due else { return }

            log.log(
                "backup overdue since \(due.formatted()), running", category: "backup")
            Task { await run() }
        }

        func adopt(_ task: BGTask) {
            log.log("scheduled backup fired", category: "backup")

            let work = Task { @MainActor [weak self] in
                await self?.run()
                task.setTaskCompleted(success: self?.failure == nil)
            }

            task.expirationHandler = { work.cancel() }
        }
    }
}
