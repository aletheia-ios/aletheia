//
//  SourceListsViewModel.swift
//  Aletheia
//
//  Created by Angelo Carasig on 5/9/2026.
//

import GRDB
import Observation
import SwiftUI

@MainActor
@Observable
final class SourceListsViewModel {
    private let database: DatabaseClient
    private let lists: SourceLists
    private var task: Task<Void, Never>?

    private(set) var items: [SourceList] = []
    private(set) var isLoading = false
    private(set) var isRefreshing = false
    var outcome: String?
    var failure: Failure?

    init(database: DatabaseClient, lists: SourceLists) {
        self.database = database
        self.lists = lists
    }

    func start() {
        guard task == nil else { return }
        task = Task { [weak self] in
            guard let self else { return }
            for await _ in changes() {
                await self.load()
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
    }

    private func changes() -> AsyncStream<Void> {
        let reader = database.reader

        return AsyncStream { continuation in
            let observation = ValueObservation.tracking { db in
                try SourceListRecord.fetchCount(db)
            }

            let cancellable = observation.start(
                in: reader,
                onError: { error in
                    AppLog.shared.log(
                        "source list observation stopped - \(error)", level: .error,
                        category: .sources)
                    continuation.finish()
                },
                onChange: { _ in continuation.yield(()) }
            )

            continuation.onTermination = { _ in cancellable.cancel() }
        }
    }

    func load() async {
        isLoading = items.isEmpty
        defer { isLoading = false }

        do {
            let loaded = try await lists.all()
            withAnimation(.smooth) { items = loaded }
        } catch {
            AppLog.shared.log("source lists load failed - \(error)", category: .sources)
            failure = Failure(presenting: error, fallback: "Couldn't Load Source Lists")
        }
    }

    func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }

        let report = await lists.refreshAll(force: true)
        await load()
        outcome = Self.sentence(for: report)
    }

    private static func sentence(for report: SourceLists.Report) -> String {
        var lines: [String] = []

        if report.changed > 0 {
            lines.append(
                report.changed == 1
                    ? "1 source list has new contents."
                    : "\(report.changed) source lists have new contents.")
        } else if report.failed == 0 {
            lines.append("No source lists have changed.")
        }

        if report.failed > 0 {
            lines.append(
                report.failed == 1
                    ? "1 source list couldn't be reached."
                    : "\(report.failed) source lists couldn't be reached.")
        }

        if report.updates > 0 {
            lines.append(
                report.updates == 1
                    ? "1 source can be updated." : "\(report.updates) sources can be updated.")
        }

        return lines.joined(separator: "\n")
    }

    func remove(_ list: SourceList) async {
        do {
            #if DEBUG
                try DemoMode.fault("source-lists-remove")
            #endif

            try await lists.remove(list)
            await load()
        } catch {
            AppLog.shared.log("source list removal failed - \(error)", category: .sources)
            failure = Failure(presenting: error, fallback: "Couldn't Remove Source List")
        }
    }
}
