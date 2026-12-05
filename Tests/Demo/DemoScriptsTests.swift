//
//  DemoScriptsTests.swift
//  Tests
//
//  Created by Angelo Carasig on 20/10/2026.
//

import Foundation
import Testing

@testable import Aletheia

@Suite("DemoScripts")
final class DemoScriptsTests {
    private let root = FileManager.default.temporaryDirectory
        .appending(path: "demo-scripts-\(UUID())", directoryHint: .isDirectory)
    private static let recorded = Date(timeIntervalSince1970: 1_700_000_000)

    deinit {
        try? FileManager.default.removeItem(at: root)
    }

    private func scripts(_ mode: DemoMode, now: Date = recorded) -> DemoScripts {
        DemoScripts(
            store: DemoStore(mode: mode, root: root), scrubber: DemoScrubber(root: root),
            now: { now })
    }

    @Test
    func key() {
        #expect(
            DemoScripts.key(slug: "demo.alpha", export: "search", arguments: #"[{"b":1,"a":2}]"#)
                == DemoScripts.key(
                    slug: "demo.alpha", export: "search", arguments: #"[{"a":2,"b":1}]"#))
    }

    @Test
    func record() async throws {
        let answer = try await scripts(.record).payload(key: "k") {
            #"{"ok":true,"value":{"scanlator":"Real Scans"}}"#
        }

        #expect(!answer.contains("Real Scans"))
        let saved = String(
            decoding: try DemoStore(mode: .replay, root: root).read("scripts", key: "k"),
            as: UTF8.self)
        #expect(saved == answer)
    }

    @Test
    func recordSkipsFailure() async throws {
        let answer = try await scripts(.record).payload(key: "k") {
            #"{"ok":false,"code":"offline","message":"Check your connection and try again."}"#
        }

        #expect(DemoScripts.failed(answer))
        #expect(throws: DemoStore.Miss.self) {
            try DemoStore(mode: .replay, root: root).read("scripts", key: "k")
        }
    }

    @Test
    func replay() async throws {
        _ = try await scripts(.record).payload(key: "k") { #"{"ok":true,"value":1}"# }

        let answer = try await scripts(.replay).payload(key: "k") {
            Issue.record("replay ran the live script")
            return ""
        }

        #expect(answer.contains(#""value":1"#))
    }

    @Test
    func miss() async {
        await #expect(throws: DemoStore.Miss.self) {
            _ = try await self.scripts(.replay).payload(key: "never") { "" }
        }
    }

    @Test
    func dates() async throws {
        _ = try await scripts(.record).payload(key: "k") { #"{"publishedDate":0}"# }
        let later = Self.recorded.addingTimeInterval(3 * 86_400)

        let answer = try await scripts(.replay, now: later).payload(key: "k") { "" }

        #expect(answer.contains(#""publishedDate":259200000"#))
    }
}
