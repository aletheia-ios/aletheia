//
//  SourceSettingsViewModel.swift
//  aletheia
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

    var bypassAdult = Preferences.Default.bypassAdultSources

    private(set) var all: [SourceRecord] = []
    private(set) var isLoading = false

    var sources: [SourceRecord] {
        bypassAdult ? all : all.filter { !isAdult($0) }
    }

    var pinned: [SourceRecord] { ordered(sources.filter { $0.pinned && !$0.disabled }) }
    var active: [SourceRecord] { ordered(sources.filter { !$0.pinned && !$0.disabled }) }
    var disabled: [SourceRecord] { ordered(sources.filter(\.disabled)) }

    init(database: DatabaseClient, registry: Compositor.Registry) {
        self.database = database
        self.registry = registry
    }

    func icon(for source: SourceRecord) -> ImageResource? {
        registry.source(slug: source.slug)?.descriptor.icon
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

        all =
            (try? await database.reader.read { db in
                try SourceRecord
                    .filter(SourceRecord.Columns.installed == true)
                    .order(SourceRecord.Columns.name.asc)
                    .fetchAll(db)
            }) ?? []
    }

    func setHideFromSearch(_ value: SearchVisibility, for id: SourceRecord.ID) async {
        try? await database.writer.write { db in
            _ =
                try SourceRecord
                .filter(key: id.rawValue)
                .updateAll(db, SourceRecord.Columns.hideFromSearch.set(to: value.rawValue))
        }
        await load()
    }

    func setRequiresFaceId(_ value: Bool, for id: SourceRecord.ID) async {
        try? await database.writer.write { db in
            _ =
                try SourceRecord
                .filter(key: id.rawValue)
                .updateAll(db, SourceRecord.Columns.requiresFaceId.set(to: value))
        }
        await load()
    }
}
