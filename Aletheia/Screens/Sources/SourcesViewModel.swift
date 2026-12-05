//
//  SourcesViewModel.swift
//  Aletheia
//
//  Created by Angelo Carasig on 5/8/2026.
//

import GRDB
import Observation
import SwiftUI

@MainActor
@Observable
final class SourcesViewModel {
    private let database: DatabaseClient
    private let registry: Compositor.Registry
    private let installer: SourceInstaller
    private let lists: SourceLists
    private var task: Task<Void, Never>?

    private(set) var sources: [SourceRecord] = []
    private(set) var loaded = false

    private(set) var listCount = 0

    private(set) var successors: [String: String] = [:]

    private var installed: [SourceRecord] { sources.filter(\.installed) }

    var pinned: [SourceRecord] { ordered(installed.filter { $0.pinned && !$0.disabled }) }
    var active: [SourceRecord] { ordered(installed.filter { !$0.pinned && !$0.disabled }) }
    var disabled: [SourceRecord] { ordered(installed.filter(\.disabled)) }

    var disconnected: [SourceRecord] { ordered(sources.filter { !$0.installed }) }

    func state(for record: SourceRecord) -> SourceState {
        SourceState(
            record: record, source: registry.source(slug: record.slug),
            obsolete: successors[record.slug] != nil)
    }

    private(set) var isRemoving = false
    private(set) var isUpdating = false
    private(set) var updates: [SourceLists.Update] = []
    var failure: Failure?

    var updatable: [SourceLists.Update] { updates.filter { $0.blocked == nil } }

    func update(for record: SourceRecord) -> String? {
        updates.first { $0.entry.slug == record.slug && $0.blocked == nil }?.entry.version
    }

    init(
        database: DatabaseClient, registry: Compositor.Registry, installer: SourceInstaller,
        lists: SourceLists
    ) {
        self.database = database
        self.registry = registry
        self.installer = installer
        self.lists = lists
    }

    func refreshLists() async {
        await lists.refreshAll()
        await reloadUpdates()
    }

    func updateAll() async {
        guard !isUpdating else { return }
        isUpdating = true
        defer { isUpdating = false }

        do {
            #if DEBUG
                try DemoMode.fault("sources-update")
            #endif

            _ = try await lists.updateAll()
        } catch {
            AppLog.shared.log("source updates failed - \(error)", category: .sources)
            failure = Failure(presenting: error, fallback: "Couldn't Update Sources")
        }
        await reloadUpdates()
    }

    private func reloadUpdates() async {
        guard let found = try? await lists.updates() else { return }
        withAnimation(.smooth) { updates = found }
    }

    func remove(_ record: SourceRecord) async {
        guard !isRemoving else { return }
        isRemoving = true
        defer { isRemoving = false }

        do {
            #if DEBUG
                try DemoMode.fault("sources-remove")
            #endif

            try await installer.uninstall(slug: record.slug)
        } catch {
            failure = Failure(presenting: error, fallback: "Couldn't Remove Source")
            AppLog.shared.log(
                "uninstall failed for '\(record.slug)' - \(error)", level: .error,
                category: .sources)
        }
    }

    private func ordered(_ records: [SourceRecord]) -> [SourceRecord] {
        records.sorted { lhs, rhs in
            let left = isAdult(lhs)
            let right = isAdult(rhs)

            guard left == right else { return !left }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
    }

    private func isAdult(_ record: SourceRecord) -> Bool {
        record.adult
    }

    func start() {
        guard task == nil else { return }

        #if DEBUG
            if DemoMode.holds("sources") { return }
        #endif

        task = Task { [weak self] in
            guard let self else { return }
            for await snapshot in observe() {
                withAnimation(.smooth) {
                    #if DEBUG
                        self.sources =
                            DemoMode.listed("AletheiaDemoHide").contains("sources")
                            ? [] : snapshot.sources
                    #else
                        self.sources = snapshot.sources
                    #endif
                    self.successors = snapshot.successors
                    self.listCount = snapshot.lists
                    self.loaded = true
                }
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
    }

    @discardableResult
    func togglePinned(_ record: SourceRecord) -> Task<Void, Never> {
        setPinned(!record.pinned, for: record)
    }

    @discardableResult
    func toggleDisabled(_ record: SourceRecord) -> Task<Void, Never> {
        setDisabled(!record.disabled, for: record)
    }

    @discardableResult
    func setPinned(_ pinned: Bool, for record: SourceRecord) -> Task<Void, Never> {
        update(slug: record.slug, field: .pinned, value: pinned)
    }

    @discardableResult
    func setDisabled(_ disabled: Bool, for record: SourceRecord) -> Task<Void, Never> {
        update(slug: record.slug, field: .disabled, value: disabled)
    }

    private enum Field {
        case pinned, disabled

        var column: Column {
            switch self {
            case .pinned: SourceRecord.Columns.pinned
            case .disabled: SourceRecord.Columns.disabled
            }
        }
    }

    private func update(slug: String, field: Field, value: Bool) -> Task<Void, Never> {
        let writer = database.writer
        return Task {
            do {
                try await writer.write { db in
                    _ =
                        try SourceRecord
                        .filter(SourceRecord.Columns.slug == slug)
                        .updateAll(db, field.column.set(to: value))
                }
            } catch {
                AppLog.shared.log(
                    "source update failed (\(slug)) - \(error)", level: .error, category: .sources)
            }
        }
    }

    struct Snapshot {
        var sources: [SourceRecord] = []
        var successors: [String: String] = [:]
        var lists = 0
    }

    private func observe() -> AsyncStream<Snapshot> {
        let reader = database.reader

        return AsyncStream { continuation in
            let observation = ValueObservation.tracking { db in
                Snapshot(
                    sources:
                        try SourceRecord
                        .order(SourceRecord.Columns.slug)
                        .fetchAll(db),
                    successors: try SourceClaimRecord.successors(in: db),
                    lists: try SourceListRecord.fetchCount(db)
                )
            }

            let cancellable = observation.start(
                in: reader,
                onError: { _ in continuation.finish() },
                onChange: { continuation.yield($0) }
            )

            continuation.onTermination = { _ in cancellable.cancel() }
        }
    }
}
