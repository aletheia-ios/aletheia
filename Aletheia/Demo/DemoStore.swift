//
//  DemoStore.swift
//  Aletheia
//
//  Created by Angelo Carasig on 20/10/2026.
//

#if DEBUG
    import Foundation
    import os

    enum DemoMode: String, Sendable {
        case record
        case replay

        static let flag = "AletheiaDemo"
        static let offlineFlag = "AletheiaDemoOffline"
        static let holdFlag = "AletheiaDemoHold"

        static var current: DemoMode? {
            UserDefaults.standard.string(forKey: flag).flatMap(DemoMode.init(rawValue:))
        }

        static var offline: Bool { UserDefaults.standard.bool(forKey: offlineFlag) }

        private static let sexualTagStems = [
            "breast", "nudity", "sex", "ecchi", "lewd", "erotic", "hentai", "incest", "rape",
            "fetish",
            "bdsm", "panty", "lolicon", "shotacon", "smut", "yaoi", "suggestive",
        ]

        private static let sexualTagNames: Set<String> = ["adult", "mature"]

        static func visibleTags(_ tags: [String]) -> [String] {
            guard current != nil else { return tags }

            return tags.filter { tag in
                !sexualTagNames.contains(tag.lowercased())
                    && !sexualTagStems.contains { tag.localizedCaseInsensitiveContains($0) }
            }
        }

        static let faultFlag = "AletheiaDemoFault"

        private static let legacyHolds: Set<String> = [
            "network", "library", "home", "storage", "logs", "activity", "sources", "bookmarks",
        ]

        private static func scopes(_ key: String) -> Set<String> {
            Set(
                (UserDefaults.standard.string(forKey: key) ?? "")
                    .split(separator: ",")
                    .map { $0.trimmingCharacters(in: .whitespaces) })
        }

        static func holds(_ scope: String) -> Bool {
            let named = scopes(holdFlag)

            return named.contains(scope) || (named.contains("YES") && legacyHolds.contains(scope))
        }

        static func park(_ scope: String, afterFirst: Bool = false) async throws {
            guard holds(scope) else { return }

            if afterFirst,
                served.withLock({ count in
                    defer { count += 1 }
                    return count
                }) == 0
            {
                return
            }

            let gate = Gate()

            try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { gate.hold($0) }
            } onCancel: {
                gate.cancel()
            }
        }

        private final class Gate: @unchecked Sendable {
            private let state = OSAllocatedUnfairLock<
                (continuation: CheckedContinuation<Void, Error>?, cancelled: Bool)
            >(
                initialState: (nil, false))

            func hold(_ continuation: CheckedContinuation<Void, Error>) {
                let cancelled = state.withLock { state -> Bool in
                    if !state.cancelled { state.continuation = continuation }
                    return state.cancelled
                }

                if cancelled { continuation.resume(throwing: CancellationError()) }
            }

            func cancel() {
                let continuation = state.withLock { state -> CheckedContinuation<Void, Error>? in
                    state.cancelled = true
                    defer { state.continuation = nil }
                    return state.continuation
                }

                continuation?.resume(throwing: CancellationError())
            }
        }

        private static let served = OSAllocatedUnfairLock(initialState: 0)

        static func listed(_ flag: String) -> Set<String> { scopes(flag) }

        static func faults(_ scope: String) -> Bool { scopes(faultFlag).contains(scope) }

        static func fault(_ scope: String) throws {
            if faults(scope) { throw Fault(scope: scope) }
        }

        struct Fault: Error {
            let scope: String
        }
    }

    struct DemoStore: Sendable {
        let mode: DemoMode
        let root: URL

        struct Miss: Error, CustomStringConvertible {
            let key: String
            var description: String { "no saved answer for \(key)" }
        }

        static let folder = URL.applicationSupportDirectory
            .appending(path: "Demo", directoryHint: .isDirectory)

        static let sidecarExtension = "req"
        private static let legacySidecarExtension = "key"

        static let shared: DemoStore? = DemoMode.current.map {
            migrateLegacySidecars(in: folder)
            return DemoStore(mode: $0, root: folder)
        }

        static func migrateLegacySidecars(in root: URL) {
            let manager = FileManager.default

            for namespace in ["http", "http.meta", "scripts"] {
                let directory = root.appending(path: namespace)
                let names =
                    (try? manager.contentsOfDirectory(atPath: directory.path(percentEncoded: false)))
                    ?? []

                for name in names where (name as NSString).pathExtension == legacySidecarExtension {
                    let old = directory.appending(path: name)
                    let new = old.deletingPathExtension().appendingPathExtension(sidecarExtension)
                    try? manager.moveItem(at: old, to: new)
                }
            }
        }

        func read(_ namespace: String, key: String) throws -> Data {
            guard let data = try? Data(contentsOf: file(namespace, key)) else {
                AppLog.shared.log("demo miss - \(key)", level: .error, category: .app)
                throw Miss(key: key)
            }
            return data
        }

        func write(_ data: Data, _ namespace: String, key: String) throws {
            let file = file(namespace, key)
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: file, options: .atomic)
            try Data(key.utf8).write(
                to: file.appendingPathExtension(Self.sidecarExtension), options: .atomic)
        }

        var recordedDate: Date? {
            (try? Data(contentsOf: root.appending(path: "recorded")))
                .flatMap { Double(String(decoding: $0, as: UTF8.self)) }
                .map(Date.init(timeIntervalSince1970:))
        }

        func markRecorded(_ date: Date) throws {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            try Data(String(date.timeIntervalSince1970).utf8)
                .write(to: root.appending(path: "recorded"), options: .atomic)
        }

        private func file(_ namespace: String, _ key: String) -> URL {
            root.appending(path: namespace).appending(path: Checksum.hex(key))
        }

        static func canonical(_ text: String) -> String {
            guard
                let object = try? JSONSerialization.jsonObject(
                    with: Data(text.utf8), options: .fragmentsAllowed),
                let data = try? JSONSerialization.data(
                    withJSONObject: object,
                    options: [.sortedKeys, .fragmentsAllowed, .withoutEscapingSlashes])
            else { return text }
            return String(decoding: data, as: UTF8.self)
        }
    }
#endif
