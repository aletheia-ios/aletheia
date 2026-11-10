//
//  Compositor+Launch.swift
//  Aletheia
//
//  Created by Angelo Carasig on 13/8/2026.
//

import BackgroundTasks
import Foundation
import Synchronization

extension Compositor {
    private actor Builder {
        static let shared = Builder()
        private var building: Task<Compositor, Error>?

        func compositor() async throws -> Compositor {
            if let building { return try await building.value }

            let task = Task {
                let database = try await Self.open()
                let compositor = Compositor(database: database)
                Compositor.built.withLock { $0 = compositor }
                return compositor
            }

            building = task

            do {
                return try await task.value
            } catch {
                building = nil
                throw error
            }
        }

        @concurrent
        private static func open() async throws -> DatabaseClient {
            try DatabaseClient()
        }
    }

    static func shared() async throws -> Compositor {
        try await Builder.shared.compositor()
    }

    private static let built = Mutex<Compositor?>(nil)

    static var current: Compositor {
        built.withLock { $0 } ?? Compositor(database: .client)
    }
}

// MARK: - Launch registration

@MainActor
enum Launch {
    private static var registered = false

    static func registerScheduledRefresh(log: AppLog = .shared) {
        guard !registered else { return }
        registered = true

        #if !targetEnvironment(simulator)
            let installed = BGTaskScheduler.shared.register(
                forTaskWithIdentifier: Constants.Tasks.scheduledRefresh,
                using: nil
            ) { task in
                Task { @MainActor in
                    guard let compositor = try? await Compositor.shared() else {
                        log.log(
                            "scheduled refresh could not build the graph", level: .error,
                            category: .refresh)
                        return task.setTaskCompleted(success: false)
                    }

                    compositor.refresh.adopt(task)
                }
            }

            log.log(
                installed
                    ? "registered \(Constants.Tasks.scheduledRefresh)"
                    : "\(Constants.Tasks.scheduledRefresh) refused - identifier not permitted",
                level: installed ? .info : .error,
                category: .app
            )
        #endif
    }

    private static var registeredMetadata = false
    private static var registeredBackup = false

    static func registerScheduledBackup(log: AppLog = .shared) {
        guard !registeredBackup else { return }
        registeredBackup = true

        #if !targetEnvironment(simulator)
            let installed = BGTaskScheduler.shared.register(
                forTaskWithIdentifier: Constants.Tasks.scheduledBackup,
                using: nil
            ) { task in
                Task { @MainActor in
                    guard let compositor = try? await Compositor.shared() else {
                        log.log(
                            "scheduled backup could not build the graph", level: .error,
                            category: .backup)
                        return task.setTaskCompleted(success: false)
                    }

                    compositor.backups.adopt(task)
                }
            }

            log.log(
                installed
                    ? "registered \(Constants.Tasks.scheduledBackup)"
                    : "\(Constants.Tasks.scheduledBackup) refused - identifier not permitted",
                level: installed ? .info : .error,
                category: .app
            )
        #endif
    }

    static func registerScheduledMetadataRefresh(log: AppLog = .shared) {
        guard !registeredMetadata else { return }
        registeredMetadata = true

        #if !targetEnvironment(simulator)
            let installed = BGTaskScheduler.shared.register(
                forTaskWithIdentifier: Constants.Tasks.scheduledMetadataRefresh,
                using: nil
            ) { task in
                Task { @MainActor in
                    guard let compositor = try? await Compositor.shared() else {
                        log.log(
                            "scheduled metadata refresh could not build the graph", level: .error,
                            category: .metadata)
                        return task.setTaskCompleted(success: false)
                    }

                    compositor.metadata.adopt(task)
                }
            }

            log.log(
                installed
                    ? "registered \(Constants.Tasks.scheduledMetadataRefresh)"
                    : "\(Constants.Tasks.scheduledMetadataRefresh) refused - identifier not permitted",
                level: installed ? .info : .error,
                category: .app
            )
        #endif
    }
}
