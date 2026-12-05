//
//  ReconnectViewModel.swift
//  Aletheia
//
//  Created by Angelo Carasig on 7/9/2026.
//

import Observation
import SwiftUI

@MainActor
@Observable
final class ReconnectViewModel {
    private let lists: SourceLists
    private let registry: Compositor.Registry
    private let missing: [LibraryBackup.SourceEntry]

    private(set) var isLoading = true
    private(set) var listRows: [ListRow] = []
    private(set) var sourceRows: [SourceRow] = []

    init(lists: SourceLists, registry: Compositor.Registry, missing: [LibraryBackup.SourceEntry]) {
        self.lists = lists
        self.registry = registry
        self.missing = missing
    }

    struct ListRow: Identifiable, Hashable {
        let url: URL
        let name: String
        let supplies: Int
        let added: Bool

        var id: URL { url }
        var host: String { url.host() ?? url.absoluteString }
    }

    struct SourceRow: Identifiable, Hashable {
        let slug: String
        let name: String
        let adult: Bool
        let state: State

        var id: String { slug }
    }

    enum State: Hashable {
        case installed
        case ready(SourceIndex.Entry, listURL: URL)
        case blocked(SourceIndex.Entry.Blocked)
        case renamed(SourceIndex.Entry, listURL: URL, from: String)
        case unmapped
    }

    var pendingLists: [ListRow] { listRows.filter { !$0.added } }

    var installable: [SourceRow] {
        sourceRows.filter {
            if case .ready = $0.state { return true }
            if case .renamed = $0.state { return true }
            return false
        }
    }

    var unmapped: [SourceRow] {
        sourceRows.filter { $0.state == .unmapped }
    }

    var remaining: [SourceRow] {
        sourceRows.filter { $0.state != .installed }
    }

    static func leaving(_ count: Int) -> String {
        count == 1
            ? """
            1 source is still disconnected. Your series and reading progress are saved, but series \
            on it can't be opened, refreshed or downloaded until it's installed. You can finish \
            this any time from Sources.
            """
            : """
            \(count) sources are still disconnected. Your series and reading progress are saved, but \
            series on them can't be opened, refreshed or downloaded until they're installed. You can \
            finish this any time from Sources.
            """
    }

    func load() async {
        defer { isLoading = false }

        let added = (try? await lists.all()) ?? []
        listRows = buildLists(added: added)
        sourceRows = buildSources(added: added)
    }

    private func buildLists(added: [SourceList]) -> [ListRow] {
        let names = Dictionary(
            added.map { ($0.record.url, $0.name) }, uniquingKeysWith: { first, _ in first })

        var counts: [URL: Int] = [:]
        for source in missing {
            guard let url = URL(string: source.listURL) else { continue }
            counts[url, default: 0] += 1
        }

        return
            counts
            .map { url, supplies in
                ListRow(
                    url: url,
                    name: names[url] ?? (url.host() ?? url.absoluteString),
                    supplies: supplies,
                    added: names[url] != nil
                )
            }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private func buildSources(added: [SourceList]) -> [SourceRow] {
        missing
            .map { source in
                SourceRow(
                    slug: source.slug,
                    name: source.name,
                    adult: source.adult,
                    state: Self.resolve(
                        source, in: added, installed: { registry.source(slug: $0) != nil })
                )
            }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    static func resolve(
        _ source: LibraryBackup.SourceEntry, in added: [SourceList], installed: (String) -> Bool
    ) -> State {
        if installed(source.slug) { return .installed }

        let preferred = URL(string: source.listURL)
        let ordered = added.sorted { left, _ in left.record.url == preferred }

        for list in ordered {
            guard let entry = list.index?.sources.first(where: { $0.slug == source.slug }) else {
                continue
            }
            if let blocked = entry.blocked { return .blocked(blocked) }
            return .ready(entry, listURL: list.record.url)
        }

        for list in ordered {
            guard
                let entry = list.index?.sources.first(where: { $0.replaces.contains(source.slug) })
            else { continue }
            if let blocked = entry.blocked { return .blocked(blocked) }
            return .renamed(entry, listURL: list.record.url, from: source.slug)
        }

        return .unmapped
    }
}
