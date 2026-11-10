//
//  ContinuedTask.swift
//  Aletheia
//
//  Created by Angelo Carasig on 10/8/2026.
//

import BackgroundTasks
import Foundation

@MainActor
final class ContinuedTask {
    struct Tick: Sendable {
        let done: Int64
        let total: Int64
        let subtitle: String
    }

    private let identifier: String
    private let tick: @MainActor () -> Tick?
    private let drift: @MainActor () -> Void
    private let log: AppLog

    private var task: BGContinuedProcessingTask?
    private var heart: Task<Void, Never>?

    private static let beat: Duration = .seconds(5)

    nonisolated init(
        identifier: String,
        log: AppLog = .shared,
        tick: @escaping @MainActor () -> Tick?,
        drift: @escaping @MainActor () -> Void = {}
    ) {
        self.identifier = identifier
        self.log = log
        self.tick = tick
        self.drift = drift
    }

    nonisolated func register(onExpire: @escaping @MainActor () -> Void) {
        #if !targetEnvironment(simulator)
            let registered = BGTaskScheduler.shared.register(
                forTaskWithIdentifier: identifier,
                using: nil
            ) { [weak self] task in
                guard let self, let task = task as? BGContinuedProcessingTask else {
                    task.setTaskCompleted(success: false)
                    return
                }
                Task { @MainActor in self.adopt(task, onExpire: onExpire) }
            }

            if registered {
                log.log("registered \(identifier)", category: .app)
            } else {
                log.log("task registration failed - \(identifier)", level: .error, category: .app)
            }
        #endif
    }

    func submit(title: String, subtitle: String) {
        guard task == nil else {
            log.log(
                "\(identifier) already live, not submitting again", level: .debug,
                category: .app)
            return
        }

        #if targetEnvironment(simulator)
            log.log(
                "\(identifier) not submitted - simulator has no continued-processing tasks",
                category: .app)
        #else
            let request = BGContinuedProcessingTaskRequest(
                identifier: identifier,
                title: title,
                subtitle: subtitle
            )

            do {
                try BGTaskScheduler.shared.submit(request)
                log.log(
                    "submitted \(identifier)", category: .app)
            } catch {
                log.log("continued-processing task not granted - \(error)", category: .app)
            }
        #endif
    }

    func advance() {
        guard let task, let now = tick(), now.total > 0 else { return }

        task.progress.totalUnitCount = now.total
        task.progress.completedUnitCount = min(now.done, now.total)
        task.updateTitle(task.title, subtitle: now.subtitle)
    }

    func finish() {
        if task != nil { log.log("finished \(identifier)", category: .app) }
        heart?.cancel()
        heart = nil
        task?.setTaskCompleted(success: true)
        task = nil
    }

    // MARK: Private

    private func adopt(_ task: BGContinuedProcessingTask, onExpire: @escaping @MainActor () -> Void)
    {
        guard tick() != nil else {
            log.log("granted \(identifier) late, completing", category: .app)
            task.setTaskCompleted(success: true)
            return
        }

        task.expirationHandler = { [log, identifier] in
            log.log("\(identifier) expired", level: .warning, category: .app)
            Task { @MainActor in onExpire() }
        }

        log.log("adopted \(identifier)", category: .app)
        self.task = task
        beat()
        advance()
    }

    private func beat() {
        heart?.cancel()
        heart = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.beat)
                guard let self, self.tick() != nil, !Task.isCancelled else { return }

                self.drift()
                self.advance()
            }
        }
    }
}
