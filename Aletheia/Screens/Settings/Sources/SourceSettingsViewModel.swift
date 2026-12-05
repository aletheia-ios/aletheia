//
//  SourceSettingsViewModel.swift
//  Aletheia
//
//  Created by Angelo Carasig on 22/8/2026.
//

import Foundation
import GRDB
import Observation
import SwiftUI
import Tagged

@MainActor
@Observable
final class SourceSettingsViewModel {
    private let database: DatabaseClient
    private let registry: Compositor.Registry
    private let lists: SourceLists?
    private let installer: SourceInstaller?

    private(set) var all: [SourceRecord] = []
    private(set) var isLoading = false
    private(set) var isRemoving = false
    private(set) var successors: [String: String] = [:]
    private(set) var updates: [SourceLists.Update] = []
    var failure: Failure?

    var sources: [SourceRecord] { all }

    var pinned: [SourceRecord] { ordered(sources.filter { $0.pinned && !$0.disabled }) }
    var active: [SourceRecord] { ordered(sources.filter { !$0.pinned && !$0.disabled }) }
    var disabled: [SourceRecord] { ordered(sources.filter(\.disabled)) }

    init(
        database: DatabaseClient,
        registry: Compositor.Registry,
        lists: SourceLists? = nil,
        installer: SourceInstaller? = nil
    ) {
        self.database = database
        self.registry = registry
        self.lists = lists
        self.installer = installer
    }

    var canRemove: Bool { installer != nil }

    func remove(_ record: SourceRecord) async {
        guard let installer, !isRemoving else { return }
        isRemoving = true
        defer { isRemoving = false }

        do {
            #if DEBUG
                try DemoMode.fault("settings-sources")
            #endif

            try await installer.uninstall(slug: record.slug)
            await load()
        } catch {
            failure = Failure(presenting: error, fallback: "Couldn't Remove Source")
            AppLog.shared.log(
                "uninstall failed for '\(record.slug)' - \(error)", level: .error,
                category: .sources)
        }
    }

    func icon(for source: SourceRecord) -> URL? {
        registry.source(slug: source.slug)?.descriptor.icon
    }

    func state(for record: SourceRecord) -> SourceState {
        SourceState(
            record: record, source: registry.source(slug: record.slug),
            obsolete: successors[record.slug] != nil)
    }

    func update(for record: SourceRecord) -> String? {
        updates.first { $0.entry.slug == record.slug && $0.blocked == nil }?.entry.version
    }

    func source(for record: SourceRecord) -> Source? {
        registry.source(slug: record.slug)
    }

    func isAdultSource(_ record: SourceRecord) -> Bool {
        isAdult(record)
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
        registry.source(slug: record.slug)?.descriptor.adultOnly == true
    }

    func load() async {
        isLoading = true
        defer { isLoading = false }

        #if DEBUG
            do { try await DemoMode.park("settings-sources") } catch { return }
        #endif

        let loaded = try? await database.reader.read { db in
            (
                sources:
                    try SourceRecord
                    .filter(SourceRecord.Columns.installed == true)
                    .order(SourceRecord.Columns.name.asc)
                    .fetchAll(db),
                successors: try SourceClaimRecord.successors(in: db)
            )
        }
        all = loaded?.sources ?? []
        successors = loaded?.successors ?? [:]

        updates = (try? await lists?.updates()) ?? []
    }

    func setHideFromSearch(_ value: SearchVisibility, for id: SourceRecord.ID) async {
        do {
            #if DEBUG
                try DemoMode.fault("settings-sources")
            #endif

            try await database.writer.write { db in
                _ =
                    try SourceRecord
                    .filter(key: id.rawValue)
                    .updateAll(db, SourceRecord.Columns.hideFromSearch.set(to: value.rawValue))
            }
        } catch {
            AppLog.shared.log(
                "source \(id.rawValue) search setting failed - \(error)", category: .sources)
            failure = Failure(presenting: error, fallback: "Couldn't Save Source Settings")
        }
        await load()
    }

    func isSearched(_ record: SourceRecord) -> Bool {
        !record.hideFromSearch.hides(
            adultSource: isAdult(record),
            includingAdultSources: AdultSourceSearch.stored.joinsSearch)
    }

    func setSearched(_ searched: Bool, for record: SourceRecord) async {
        guard let id = record.id else { return }
        let value: SearchVisibility = searched ? .shown : .hidden

        if let index = all.firstIndex(where: { $0.id == id }) {
            all[index].hideFromSearch = value
        }
        await setHideFromSearch(value, for: id)
    }

    func set(_ value: Visibility, at column: Column, for id: SourceRecord.ID) async {
        do {
            #if DEBUG
                try DemoMode.fault("settings-sources")
            #endif

            try await database.writer.write { db in
                _ =
                    try SourceRecord
                    .filter(key: id.rawValue)
                    .updateAll(db, column.set(to: value.rawValue))
            }
        } catch {
            AppLog.shared.log(
                "source \(id.rawValue) \(column.name) setting failed - \(error)", category: .sources
            )
            failure = Failure(presenting: error, fallback: "Couldn't Save Source Settings")
        }
        await load()
    }

    func setRequiresFaceId(_ value: Bool, for id: SourceRecord.ID) async {
        do {
            try await database.writer.write { db in
                _ =
                    try SourceRecord
                    .filter(key: id.rawValue)
                    .updateAll(db, SourceRecord.Columns.requiresFaceId.set(to: value))
            }
        } catch {
            AppLog.shared.log(
                "source \(id.rawValue) privacy setting failed - \(error)", category: .sources)
            failure = Failure(presenting: error, fallback: "Couldn't Save Source Settings")
        }
        await load()
    }
}
