//
//  MigrationComposer.swift
//  Aletheia
//
//  Created by Angelo Carasig on 18/8/2026.
//

import Foundation
import Observation
import SwiftUI

private enum MigrationComposerLayout {
    static let pageSize = 20
}

@MainActor
@Observable
final class MigrationComposer<Entry: MigrationEntry> {
    private let source: any MigrationSource<Entry>
    private let searching: any MigrationSearching
    private let committing: any MigrationCommitting<Entry>
    private let precheck: (([Entry]) async -> Set<Entry.ID>)?
    private let initialMatch: (Entry) -> MigrationMatch
    private let log: AppLog

    private(set) var availableSources: [Source]
    var selectedSourceSlugs: Set<String>

    private(set) var loading = false
    private(set) var loaded = false
    private(set) var rows: [MigrationRow<Entry>] = []
    private(set) var loadFailure: String?

    var page = 0
    var filter = RowFilter.remaining {
        didSet {
            guard filter != oldValue else { return }
            page = 0
        }
    }

    private let precheckLabel: String

    enum RowFilter: CaseIterable, Identifiable, Hashable {
        case remaining
        case precheckMatched
        case saved
        case failed

        var id: Self { self }
    }

    init(
        source: any MigrationSource<Entry>,
        searching: any MigrationSearching,
        committing: any MigrationCommitting<Entry>,
        registry: Compositor.Registry,
        precheck: (([Entry]) async -> Set<Entry.ID>)? = nil,
        precheckLabel: String = "Already Linked",
        initialMatch: @escaping (Entry) -> MigrationMatch = { _ in .idle },
        log: AppLog = .shared
    ) {
        self.source = source
        self.searching = searching
        self.committing = committing
        self.precheck = precheck
        self.initialMatch = initialMatch
        self.precheckLabel = precheckLabel
        self.log = log

        self.availableSources = registry.sources
        self.selectedSourceSlugs = []
    }

    var selectedSources: [Source] {
        availableSources.filter { selectedSourceSlugs.contains($0.descriptor.slug) }
    }

    var sourcesBySlug: [String: Source] {
        Dictionary(uniqueKeysWithValues: availableSources.map { ($0.descriptor.slug, $0) })
    }

    var filters: [RowFilter] {
        precheck == nil ? RowFilter.allCases.filter { $0 != .precheckMatched } : RowFilter.allCases
    }

    func label(for filter: RowFilter) -> String {
        switch filter {
        case .remaining: "Remaining"
        case .precheckMatched: precheckLabel
        case .saved: "Saved"
        case .failed: "Skipped"
        }
    }

    private var filteredRows: [MigrationRow<Entry>] {
        switch filter {
        case .remaining: rows.filter { !$0.precheckMatched && !$0.isSettled }
        case .precheckMatched: rows.filter { $0.precheckMatched }
        case .saved: rows.filter { $0.outcome == .saved }
        case .failed: rows.filter { if case .skipped = $0.outcome { true } else { false } }
        }
    }

    var pageCount: Int {
        filteredRows.isEmpty
            ? 0
            : (filteredRows.count + MigrationComposerLayout.pageSize - 1)
                / MigrationComposerLayout.pageSize
    }

    var currentPageRows: [MigrationRow<Entry>] {
        let start = page * MigrationComposerLayout.pageSize
        guard start < filteredRows.count else { return [] }
        return Array(
            filteredRows[start..<min(start + MigrationComposerLayout.pageSize, filteredRows.count)])
    }

    func count(for filter: RowFilter) -> Int {
        switch filter {
        case .remaining: rows.count { !$0.precheckMatched && !$0.isSettled }
        case .precheckMatched: rows.count { $0.precheckMatched }
        case .saved: savedCount
        case .failed: rows.count { if case .skipped = $0.outcome { true } else { false } }
        }
    }

    var savedCount: Int { rows.count { $0.outcome == .saved } }
    var skippedCount: Int { count(for: .failed) }

    // MARK: Setup

    func toggleSource(_ slug: String) {
        if selectedSourceSlugs.contains(slug) {
            selectedSourceSlugs.remove(slug)
        } else {
            selectedSourceSlugs.insert(slug)
        }
    }

    func start() async {
        guard !loading else { return }
        loading = true
        defer { loading = false }

        do {
            #if DEBUG
                try await DemoMode.park("settings-migration")
                try DemoMode.fault("settings-migration")
            #endif

            let entries = try await source.fetch()
            let matched = await precheck?(entries) ?? []
            rows = entries.map {
                MigrationRow(
                    entry: $0, precheckMatched: matched.contains($0.id),
                    covered: isCovered($0), match: initialMatch($0))
            }
            loadFailure = nil
            loaded = true
        } catch {
            loadFailure = Failure(error, fallback: "Couldn't load your series").sentence
            log.log("migration fetch failed - \(error)", level: .error, category: .transfer)
        }
    }

    private func isCovered(_ entry: Entry) -> Bool {
        !selectedSourceSlugs.isEmpty && selectedSourceSlugs.isSubset(of: entry.attachedSourceSlugs)
    }

    // MARK: Queue

    func searchAllOnCurrentPage() async {
        let ids = currentPageRows.filter { $0.match == .idle && !$0.covered }.map(\.id)
        for id in ids {
            await search(id)
        }
    }

    var exactOnCurrentPage: [MigrationRow<Entry>] {
        currentPageRows.filter { row in
            guard row.canSave, let selected = row.match.selected else { return false }
            let exact = row.match.candidates.filter { $0.matches(title: row.entry.title) }
            return exact == [selected]
        }
    }

    func saveExactOnCurrentPage() async {
        for id in exactOnCurrentPage.map(\.id) {
            guard !Task.isCancelled else { return }
            await save(id)
        }
    }

    func search(_ id: Entry.ID, query: String? = nil) async {
        guard let index = rows.firstIndex(where: { $0.id == id }) else { return }
        let title = query ?? rows[index].entry.title
        rows[index].match = .searching
        rows[index].outcome = nil

        #if DEBUG
            if query != nil, DemoMode.holds("settings-migration-picker") {
                switch query {
                case "emptyqq": rows[index].match = .notFound
                case "failqq": rows[index].match = .failed("Every source failed to respond.")
                default: do { try await DemoMode.park("settings-migration-picker") } catch {}
                }

                return
            }

            if DemoMode.faults("settings-migration-search") {
                rows[index].match = .failed("Every source failed to respond.")
                return
            }

            do { try await DemoMode.park("settings-migration-searching") } catch { return }

            if DemoMode.holds("settings-migration-notfound") {
                rows[index].match = .notFound
                return
            }

            if DemoMode.holds("settings-migration-found") {
                let slug = selectedSources.first?.descriptor.slug ?? "demo"
                let candidates = [title, "\(title) (Remake)"].enumerated().map { offset, name in
                    MigrationCandidate(
                        sourceSlug: slug,
                        stub: SeriesStub(slug: "demo-\(offset)", title: name, cover: nil))
                }
                rows[index].match = .found(candidates, selected: candidates.first)
                return
            }
        #endif

        let attached = rows[index].entry.attachedSourceSlugs
        let match = await searching.search(
            title: title, in: selectedSources.filter { !attached.contains($0.descriptor.slug) })

        guard let index = rows.firstIndex(where: { $0.id == id }) else { return }
        rows[index].match = match
    }

    func select(_ candidate: MigrationCandidate, for id: Entry.ID) {
        guard let index = rows.firstIndex(where: { $0.id == id }) else { return }
        let picked = rows[index].match.selected == candidate ? nil : candidate
        rows[index].match = .found(rows[index].match.candidates, selected: picked)
        rows[index].outcome = nil
    }

    func save(_ id: Entry.ID) async {
        guard let index = rows.firstIndex(where: { $0.id == id }),
            let candidate = rows[index].match.selected
        else { return }

        withAnimation(.settle) { rows[index].saving = true }

        #if DEBUG
            if DemoMode.holds("settings-migration-found") {
                withAnimation(.settle) {
                    rows[index].saving = false
                    rows[index].outcome = .saved
                }
                return
            }
        #endif

        let outcome = await committing.commit(rows[index].entry, candidate: candidate)

        guard let index = rows.firstIndex(where: { $0.id == id }) else { return }
        withAnimation(.settle) {
            rows[index].saving = false
            rows[index].outcome = outcome
        }
    }

    func unskip(_ id: Entry.ID) {
        guard let index = rows.firstIndex(where: { $0.id == id }),
            case .skipped = rows[index].outcome
        else { return }

        withAnimation(.settle) { rows[index].outcome = nil }
    }

    func skip(_ id: Entry.ID) {
        guard let index = rows.firstIndex(where: { $0.id == id }) else { return }

        withAnimation(.settle) {
            switch rows[index].outcome {
            case .failed(let reason): rows[index].outcome = .skipped(reason)
            case .cancelled: rows[index].outcome = .skipped("Stopped")
            case .saved, .skipped: break
            case nil:
                if rows[index].covered {
                    rows[index].outcome = .skipped("Already available on all selected sources.")
                    return
                }

                switch rows[index].match {
                case .notFound: rows[index].outcome = .skipped("No match found.")
                case .failed(let reason): rows[index].outcome = .skipped(reason)
                case .found: rows[index].outcome = .skipped("Skipped by you.")
                case .idle, .searching: break
                }
            }
        }
    }
}
