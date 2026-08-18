//
//  AppLog.swift
//  aletheia
//
//  Created by Angelo Carasig on 5/8/2026.
//

import Foundation
import os

actor AppLog {
    nonisolated static let shared = AppLog()

    struct Entry: Identifiable, Sendable {
        let id = UUID()
        let date: Date
        let level: Level
        let category: String
        let message: String

        var line: String {
            "\(date.formatted(.iso8601.time(includingFractionalSeconds: true))) [\(level.mark)] [\(category)] \(message)"
        }
    }

    enum Level: String, Sendable, CaseIterable {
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

    private nonisolated let intake: AsyncStream<Entry>
    private nonisolated let feed: AsyncStream<Entry>.Continuation

    private var readers: [UUID: AsyncStream<Entry>.Continuation] = [:]

    private var handle: FileHandle?

    private let mirror = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? Constants.App.identifier,
        category: "app"
    )

    private enum Rotation {
        static let limit: UInt64 = 5 * 1024 * 1024
        static let current = "aletheia.log"
        static let previous = "aletheia.1.log"
    }

    private nonisolated var current: URL { Constants.Paths.logs.appending(path: Rotation.current) }
    private nonisolated var previous: URL {
        Constants.Paths.logs.appending(path: Rotation.previous)
    }

    private init() {
        (intake, feed) = AsyncStream.makeStream(of: Entry.self, bufferingPolicy: .unbounded)
    }

    nonisolated func start() {
        Task { await drain() }
    }

    // MARK: Writing

    nonisolated func log(_ message: String, level: Level = .info, category: String = "app") {
        feed.yield(Entry(date: .now, level: level, category: category, message: message))
    }

    private func drain() async {
        open()

        for await entry in intake {
            append(entry)
            for reader in readers.values { reader.yield(entry) }
            echo(entry)
        }
    }

    private func open() {
        let manager = FileManager.default
        let path = current.path(percentEncoded: false)

        if !manager.fileExists(atPath: path) {
            manager.createFile(atPath: path, contents: nil)
        }

        handle = try? FileHandle(forWritingTo: current)
        _ = try? handle?.seekToEnd()
    }

    private func append(_ entry: Entry) {
        rotate()
        try? handle?.write(contentsOf: Data((entry.line + "\n").utf8))
    }

    private func rotate() {
        guard let size = try? handle?.offset(), size > Rotation.limit else { return }

        try? handle?.close()
        handle = nil

        let manager = FileManager.default
        try? manager.removeItem(at: previous)
        try? manager.moveItem(at: current, to: previous)

        open()
    }

    private func echo(_ entry: Entry) {
        switch entry.level {
        case .debug:
            mirror.debug("[\(entry.category, privacy: .public)] \(entry.message, privacy: .public)")
        case .info:
            mirror.info("[\(entry.category, privacy: .public)] \(entry.message, privacy: .public)")
        case .warning:
            mirror.warning(
                "[\(entry.category, privacy: .public)] \(entry.message, privacy: .public)")
        case .error:
            mirror.error("[\(entry.category, privacy: .public)] \(entry.message, privacy: .public)")
        }
    }

    // MARK: Reading

    func history() -> [String] {
        [previous, current]
            .compactMap { try? String(contentsOf: $0, encoding: .utf8) }
            .flatMap { $0.split(separator: "\n", omittingEmptySubsequences: true) }
            .map(String.init)
    }

    func live() -> AsyncStream<Entry> {
        let id = UUID()
        let (stream, continuation) = AsyncStream.makeStream(
            of: Entry.self, bufferingPolicy: .unbounded)

        readers[id] = continuation
        continuation.onTermination = { [weak self] _ in
            Task { await self?.release(id) }
        }

        return stream
    }

    private func release(_ id: UUID) {
        readers[id] = nil
    }

    // MARK: Export

    nonisolated func files() -> [URL] {
        [previous, current].filter {
            FileManager.default.fileExists(atPath: $0.path(percentEncoded: false))
        }
    }

    func clear() {
        try? handle?.close()
        handle = nil

        let manager = FileManager.default
        try? manager.removeItem(at: current)
        try? manager.removeItem(at: previous)

        open()
    }
}
