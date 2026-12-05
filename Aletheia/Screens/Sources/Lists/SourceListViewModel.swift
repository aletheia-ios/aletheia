//
//  SourceListViewModel.swift
//  Aletheia
//
//  Created by Angelo Carasig on 5/9/2026.
//

import GRDB
import Observation
import SwiftUI

@MainActor
@Observable
final class SourceListViewModel {
    private let database: DatabaseClient
    private let lists: SourceLists
    private let list: SourceList
    private let installer: SourceInstaller?

    private(set) var index: SourceIndex?
    private(set) var isLoading = true
    private(set) var isRemoving = false
    private(set) var isRefreshing = false
    private(set) var refreshedDate: Date?
    private var installed: [String: SourceRecord] = [:]

    var outcome: String?
    var failure: Failure?
    private(set) var loadFailure: Failure?

    init(
        database: DatabaseClient,
        lists: SourceLists,
        list: SourceList,
        installer: SourceInstaller? = nil
    ) {
        self.database = database
        self.lists = lists
        self.list = list
        self.installer = installer
        self.index = list.index
        self.refreshedDate = list.record.refreshedDate
    }

    func remove(_ slug: String) async {
        guard let installer, !isRemoving else { return }
        isRemoving = true
        defer { isRemoving = false }

        do {
            #if DEBUG
                try DemoMode.fault("source-list-action")
            #endif

            try await installer.uninstall(slug: slug)
            await reload()
        } catch {
            failure = Failure(presenting: error, fallback: "Couldn't Remove Source")
            AppLog.shared.log(
                "uninstall failed for '\(slug)' - \(error)", level: .error, category: .sources)
        }
    }

    enum State: Hashable {
        case install
        case update(from: String)
        case installed
        case elsewhere(host: String)
        case blocked(SourceIndex.Entry.Blocked)
    }

    var entries: [SourceIndex.Entry] {
        #if DEBUG
            if DemoMode.faults("source-list-empty") || DemoMode.holds("source-list") { return [] }
        #endif

        let all = index?.sources ?? []
        return all.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    var dropped: [SourceRecord] {
        let published = Set((index?.sources ?? []).map(\.slug))
        return installed.values
            .filter {
                $0.installed && $0.listURL == list.record.url && !published.contains($0.slug)
            }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    func state(for entry: SourceIndex.Entry) -> State {
        if let blocked = entry.blocked { return .blocked(blocked) }

        guard let row = installed[entry.slug], row.installed else { return .install }
        #if DEBUG
            if DemoMode.listed("AletheiaDemoElsewhere").contains(entry.slug) {
                return .elsewhere(host: "other.example")
            }
        #endif
        if let from = row.listURL, from != list.record.url {
            return .elsewhere(host: from.host() ?? from.absoluteString)
        }
        guard entry.version.compare(row.version, options: .numeric) == .orderedDescending else {
            return .installed
        }
        return .update(from: row.version)
    }

    func load() async {
        isLoading = true
        loadFailure = nil
        defer { isLoading = false }
        await reloadInstalled()

        do {
            #if DEBUG
                try await DemoMode.park("source-list")
                try DemoMode.fault("source-list-load")
            #endif

            let refreshed = try await lists.refresh(list)
            withAnimation(.smooth) { index = refreshed.index }
            await reloadRefreshedDate()
        } catch {
            AppLog.shared.log("source list load failed - \(error)", category: .sources)

            #if DEBUG
                guard index == nil || DemoMode.faults("source-list-load") else { return }
            #else
                guard index == nil else { return }
            #endif

            loadFailure = Failure(presenting: error, fallback: "Couldn't Load Source List")
        }
    }

    func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }

        do {
            #if DEBUG
                try DemoMode.fault("source-list-action")
            #endif

            let refreshed = try await lists.refresh(list, force: true)
            withAnimation(.smooth) {
                index = refreshed.index
                loadFailure = nil
            }
            await reloadRefreshedDate()
            await reloadInstalled()

            let updatable = entries.filter {
                if case .update = state(for: $0) { return true }
                return false
            }
            outcome = Self.sentence(changed: refreshed.isChanged, updatable: updatable.count)
        } catch {
            AppLog.shared.log("source list refresh failed - \(error)", category: .sources)
            failure = Failure(presenting: error, fallback: "Couldn't Check for Updates")
        }
    }

    private static func sentence(changed: Bool, updatable: Int) -> String {
        var lines = [changed ? "This source list has new contents." : "Nothing has changed."]

        if updatable > 0 {
            lines.append(
                updatable == 1
                    ? "1 source can be updated." : "\(updatable) sources can be updated.")
        }

        return lines.joined(separator: "\n")
    }

    func reload() async {
        await reloadInstalled()
    }

    private func reloadRefreshedDate() async {
        let url = list.record.url
        let fetched = try? await database.reader.read { db in
            try SourceListRecord
                .filter(SourceListRecord.Columns.url == url)
                .fetchOne(db)
        }

        if let record = fetched ?? nil {
            refreshedDate = record.refreshedDate
        }
    }

    private func reloadInstalled() async {
        let reader = database.reader
        let rows = try? await reader.read { db in
            try SourceRecord.fetchAll(db)
        }
        installed = Dictionary(
            (rows ?? []).map { ($0.slug, $0) }, uniquingKeysWith: { first, _ in first })
    }
}
