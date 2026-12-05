//
//  DemoScrubberTests.swift
//  Tests
//
//  Created by Angelo Carasig on 20/10/2026.
//

import Foundation
import Testing

@testable import Aletheia

@Suite("DemoScrubber")
final class DemoScrubberTests {
    private let root = FileManager.default.temporaryDirectory
        .appending(path: "demo-scrub-\(UUID())", directoryHint: .isDirectory)

    deinit {
        try? FileManager.default.removeItem(at: root)
    }

    private func object(_ text: String) throws -> [String: Any] {
        try #require(
            try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
    }

    @Test
    func stable() {
        let scrubber = DemoScrubber(root: root)

        #expect(scrubber.group("Real Scans") == scrubber.group("Real Scans"))
    }

    @Test
    func injective() {
        let scrubber = DemoScrubber(root: root)

        let made = (0..<40).map { scrubber.group("group \($0)") }

        #expect(Set(made).count == 40)
    }

    @Test
    func orderFree() {
        let real = (0..<30).map { "group \($0)" }
        let first = DemoScrubber(root: root)
        let second = DemoScrubber(root: root.appending(path: "other"))

        let forward = real.map { first.group($0) }
        let backward = real.reversed().map { second.group($0) }

        #expect(forward == backward.reversed())
        #expect(first.reader("sam") == second.reader("sam"))
    }

    @Test
    func persisted() throws {
        let first = DemoScrubber(root: root)
        let name = first.group("Real Scans")

        try first.save()

        #expect(DemoScrubber(root: root).group("Real Scans") == name)
    }

    @Test
    func scanlator() throws {
        let scrubber = DemoScrubber(root: root)
        let payload = #"{"ok":true,"value":[{"slug":"c1","scanlator":"Real Scans","number":1}]}"#

        let value = try #require(try object(scrubber.scrub(payload))["value"] as? [[String: Any]])

        #expect(value[0]["scanlator"] as? String == scrubber.group("Real Scans"))
        #expect(value[0]["slug"] as? String == "c1")
    }

    @Test
    func author() throws {
        let scrubber = DemoScrubber(root: root)
        let payload =
            #"{"author":{"name":"realname","avatar":"https://a.test/a.png","profileURL":"https://a.test/u"}}"#

        let author = try #require(try object(scrubber.scrub(payload))["author"] as? [String: Any])

        #expect(author["name"] as? String == scrubber.reader("realname"))
        #expect(author["avatar"] == nil)
        #expect(author["profileURL"] == nil)
    }

    @Test
    func shift() throws {
        let payload = #"{"publishedDate":1000,"replies":[{"postedDate":2000}],"number":5}"#

        let moved = try object(DemoScrubber.shift(payload, byDays: 2))

        #expect(moved["publishedDate"] as? Double == 1000.0 + 2 * 86_400_000)
        let replies = try #require(moved["replies"] as? [[String: Any]])
        #expect(replies[0]["postedDate"] as? Double == 2000.0 + 2 * 86_400_000)
        #expect(moved["number"] as? Double == 5)
    }
}
