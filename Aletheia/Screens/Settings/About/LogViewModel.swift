//
//  LogViewModel.swift
//  Aletheia
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Observation
import SwiftUI
import UniformTypeIdentifiers

@MainActor
@Observable
final class LogViewModel {
    static let availableLevels: [AppLog.Level] = [.error, .warning, .info]

    private(set) var entries: [AppLog.Entry] = []
    private(set) var loaded = false
    private(set) var loadFailure: Failure?
    private(set) var storageFailure: String?
    private(set) var busy = false
    var levels = Set(LogViewModel.availableLevels)
    var category: AppLog.Category?
    var query = ""
    private(set) var following = true
    private(set) var pendingCount = 0
    @ObservationIgnored private var latest: [AppLog.Entry] = []
    var actionFailure: Failure?
    var showingFailure = false
    var exportDocument: LogDocument?
    var exporting = false
    var exportName = "aletheia-logs"

    var visible: [AppLog.Entry] {
        let levels = levels
        let category = category
        let query = query
        return entries.filter {
            levels.contains($0.level) && (category == nil || $0.category == category)
                && Self.matches($0, query: query)
        }
    }

    var phase: LoadPhase {
        if loadFailure != nil { return .failed }
        if !loaded { return .pending }
        return visible.isEmpty ? .empty : .content
    }

    var filterCount: Int {
        return (levels == Set(Self.availableLevels) ? 0 : 1) + (category == nil ? 0 : 1)
    }

    var filtering: Bool {
        filterCount > 0 || !query.isEmpty
    }

    var categories: [AppLog.Category] {
        var present = Set(entries.map(\.category))
        if let category { present.insert(category) }
        return present.sorted { $0.rawValue < $1.rawValue }
    }

    func count(_ level: AppLog.Level?) -> Int {
        return entries.filter {
            (level == nil || $0.level == level) && (category == nil || $0.category == category)
                && Self.matches($0, query: query)
        }.count
    }

    private static func matches(_ entry: AppLog.Entry, query: String) -> Bool {
        query.isEmpty || entry.message.localizedStandardContains(query)
            || entry.category.rawValue.localizedStandardContains(query)
    }

    func clearFilters() {
        levels = Set(Self.availableLevels)
        category = nil
        query = ""
    }

    func toggle(_ level: AppLog.Level) {
        if levels.contains(level) {
            levels.remove(level)
        } else {
            levels.insert(level)
        }
    }

    func removeFilter(_ level: AppLog.Level) {
        levels.remove(level)
        if levels.isEmpty { levels = Set(Self.availableLevels) }
    }

    func pause() { following = false }

    func resume() {
        entries = latest
        pendingCount = 0
        following = true
    }

    func observe() async {
        #if DEBUG
            if DemoMode.holds("logs") { return }
        #endif

        loadFailure = nil
        do {
            #if DEBUG
                try DemoMode.fault("logs")
            #endif

            let subscription = try await AppLog.shared.subscribe()
            guard !Task.isCancelled else { return }
            accept(subscription.snapshot)
            for await _ in subscription.updates {
                let snapshot = try await AppLog.shared.snapshot()
                guard !Task.isCancelled else { return }
                accept(snapshot)
            }
        } catch {
            guard !Failure.isCancellation(error) else { return }
            loadFailure = Failure(error, fallback: "Couldn't Read Logs")
        }
    }

    private func accept(_ snapshot: AppLog.Snapshot) {
        latest = snapshot.entries
        if following || !loaded {
            entries = latest
            pendingCount = 0
        } else if let last = entries.last,
            let index = latest.firstIndex(where: { $0.id == last.id })
        {
            pendingCount = latest.count - index - 1
        } else {
            pendingCount = latest.count
        }
        storageFailure = snapshot.storageFailure
        #if DEBUG
            if DemoMode.holds("logs-storage-warning") { storageFailure = "Demo storage failure" }
        #endif
        loaded = true
    }

    func clear() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            try await AppLog.shared.clear()
            entries = []
            latest = []
            pendingCount = 0
            following = true
            loadFailure = nil
            storageFailure = nil
            loaded = true
            clearFilters()
        } catch {
            failed(error, title: "Couldn't Clear Logs")
        }
    }

    func prepareExport(visibleOnly: Bool = false) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            #if DEBUG
                try DemoMode.fault("logs-action")
            #endif

            let text: String
            if visibleOnly {
                text = visible.map(\.line).joined(separator: "\n")
            } else {
                text = try await AppLog.shared.export()
            }
            guard !Task.isCancelled else { return }
            exportName = visibleOnly ? "aletheia-visible-logs" : "aletheia-logs"
            exportDocument = LogDocument(text: text)
            exporting = true
        } catch {
            failed(error, title: "Couldn't Export Logs")
        }
    }

    func exported(_ result: Result<URL, Error>) {
        exportDocument = nil
        if case .failure(let error) = result { failed(error, title: "Couldn't Export Logs") }
    }

    private func failed(_ error: Error, title: String) {
        guard !Failure.isCancellation(error) else { return }
        actionFailure = Failure(error, fallback: title)
        showingFailure = true
    }
}

struct LogDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.plainText] }
    let text: String

    init(text: String) { self.text = text }

    init(configuration: ReadConfiguration) throws {
        text = String(decoding: configuration.file.regularFileContents ?? Data(), as: UTF8.self)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}
