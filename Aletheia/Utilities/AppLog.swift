//
//  AppLog.swift
//  Aletheia
//
//  Created by Angelo Carasig on 5/8/2026.
//

import Foundation
import os

actor AppLog {
    nonisolated static let shared = AppLog()
    nonisolated static let screenLimit = 2_000

    enum Category: String, Codable, Sendable, CaseIterable {
        case app, library, details, reader, refresh, metadata, downloads, assets
        case backup, transfer, sources, auth, trackers, search, network, recommendations, translate
        case crash
    }

    enum Level: String, Codable, Sendable, CaseIterable {
        case debug, info, warning, error

        var mark: String {
            switch self {
            case .debug: "DBG"
            case .info: "INF"
            case .warning: "WRN"
            case .error: "ERR"
            }
        }
    }

    struct Entry: Identifiable, Codable, Sendable {
        let id: UUID
        let date: Date
        let level: Level
        let category: Category
        let message: String

        var line: String {
            "\(date.formatted(.iso8601)) [\(level.mark)] [\(category.rawValue)] \(message)"
        }
    }

    struct Snapshot: Sendable {
        let entries: [Entry]
        let storageFailure: String?
    }

    struct Subscription: Sendable {
        let snapshot: Snapshot
        let updates: AsyncStream<Void>
    }

    private enum Command: Sendable {
        case entry(Entry)
        case flush(CheckedContinuation<Void, Never>)
    }

    private enum Storage {
        static let limit: UInt64 = 5 * 1024 * 1024
        static let current = "support.jsonl"
        static let previous = "support.1.jsonl"
    }

    private nonisolated let intake: AsyncStream<Command>
    private nonisolated let feed: AsyncStream<Command>.Continuation
    private nonisolated let mirror = Logger(subsystem: Constants.App.identifier, category: "app")
    private var readers: [UUID: AsyncStream<Void>.Continuation] = [:]
    private var handle: FileHandle?
    private var started = false
    private var storageFailure: String?
    private var lostEntries = 0
    private var recent: [Entry]?

    private var current: URL { Constants.Paths.logs.appending(path: Storage.current) }
    private var previous: URL { Constants.Paths.logs.appending(path: Storage.previous) }

    private init() {
        (intake, feed) = AsyncStream.makeStream(of: Command.self)
    }

    nonisolated func start() {
        Task { await drain() }
    }

    // MARK: Writing

    nonisolated func log(_ message: Message, level: Level? = nil, category: Category = .app) {
        guard !message.cancelled else { return }

        var text = message.value

        #if DEBUG
            text = DemoSources.shared?.scrub(text) ?? text
        #endif

        let entry = Entry(
            id: UUID(), date: .now,
            level: level == .debug ? .debug : message.failureLevel ?? level ?? .info,
            category: category, message: text)
        echo(entry)
        guard entry.level != .debug else { return }
        feed.yield(.entry(entry))
    }

    private func drain() async {
        guard !started else { return }
        started = true
        for await command in intake {
            switch command {
            case .entry(let entry):
                do {
                    if lostEntries > 0 {
                        let recovered = Entry(
                            id: UUID(), date: .now, level: .warning, category: .app,
                            message: "log storage back, lost \(lostEntries) entries")
                        try append(recovered)
                        echo(recovered)
                        recent?.append(recovered)
                        lostEntries = 0
                    }
                    try append(entry)
                    storageFailure = nil
                } catch {
                    lostEntries += 1
                    try? handle?.close()
                    handle = nil
                    report(error)
                }
                if recent != nil {
                    recent?.append(entry)
                    if let count = recent?.count, count > Self.screenLimit {
                        recent?.removeFirst(count - Self.screenLimit)
                    }
                }
                changed()
            case .flush(let continuation):
                continuation.resume()
            }
        }
    }

    private func flush() async {
        start()
        await withCheckedContinuation { continuation in
            _ = feed.yield(.flush(continuation))
        }
    }

    private func open() throws {
        guard handle == nil else { return }
        if !FileManager.default.fileExists(atPath: current.path()) {
            try Data().write(to: current, options: .atomic)
        }
        let opened = try FileHandle(forWritingTo: current)
        _ = try opened.seekToEnd()
        handle = opened
    }

    private func append(_ entry: Entry) throws {
        try open()
        guard let handle else { throw CocoaError(.fileWriteUnknown) }
        var data = try JSONEncoder().encode(entry)
        data.append(0x0A)
        if try handle.offset() + UInt64(data.count) > Storage.limit {
            try handle.close()
            self.handle = nil
            let manager = FileManager.default
            if manager.fileExists(atPath: previous.path()) { try manager.removeItem(at: previous) }
            try manager.moveItem(at: current, to: previous)
            try open()
        }
        guard let writer = self.handle else { throw CocoaError(.fileWriteUnknown) }
        try writer.write(contentsOf: data)
    }

    private func report(_ error: Error) {
        let detail = Self.describe(error)
        if storageFailure != detail {
            mirror.error("log storage failed - \(detail, privacy: .public)")
        }
        storageFailure = detail
    }

    private nonisolated func echo(_ entry: Entry) {
        let category = entry.category.rawValue
        switch entry.level {
        case .debug:
            mirror.debug("[\(category, privacy: .public)] \(entry.message, privacy: .public)")
        case .info:
            mirror.info("[\(category, privacy: .public)] \(entry.message, privacy: .public)")
        case .warning:
            mirror.warning("[\(category, privacy: .public)] \(entry.message, privacy: .public)")
        case .error:
            mirror.error("[\(category, privacy: .public)] \(entry.message, privacy: .public)")
        }
    }

    // MARK: Reading

    private func history() throws -> [Entry] {
        let decoder = JSONDecoder()
        var entries: [Entry] = []
        for url in [previous, current] where FileManager.default.fileExists(atPath: url.path()) {
            let data = try Data(contentsOf: url)
            for line in data.split(separator: 0x0A) {
                entries.append(try decoder.decode(Entry.self, from: Data(line)))
            }
        }
        return entries
    }

    func snapshot() async throws -> Snapshot {
        await flush()
        return try makeSnapshot()
    }

    private func makeSnapshot() throws -> Snapshot {
        if recent == nil { recent = Array(try history().suffix(Self.screenLimit)) }
        return Snapshot(entries: recent ?? [], storageFailure: storageFailure)
    }

    func subscribe() async throws -> Subscription {
        await flush()
        let snapshot = try makeSnapshot()
        let id = UUID()
        let (stream, continuation) = AsyncStream.makeStream(
            of: Void.self, bufferingPolicy: .bufferingNewest(1))
        readers[id] = continuation
        continuation.onTermination = { [weak self] _ in
            Task { await self?.release(id) }
        }
        return Subscription(snapshot: snapshot, updates: stream)
    }

    private func release(_ id: UUID) { readers[id] = nil }

    private func changed() {
        for reader in readers.values { reader.yield(()) }
    }

    // MARK: Export

    func export() async throws -> String {
        await flush()
        if storageFailure != nil { throw CocoaError(.fileWriteUnknown) }
        return try history().map(\.line).joined(separator: "\n")
    }

    func clear() async throws {
        await flush()
        do {
            try handle?.close()
            handle = nil
            let manager = FileManager.default
            for url in [previous, current] where manager.fileExists(atPath: url.path()) {
                try manager.removeItem(at: url)
            }
            try open()
            recent = []
            storageFailure = nil
            lostEntries = 0
            changed()
        } catch {
            recent = nil
            report(error)
            changed()
            throw error
        }
    }
}
