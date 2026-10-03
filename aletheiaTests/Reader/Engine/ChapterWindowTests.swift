//
//  ChapterWindowTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Testing
@testable import aletheia

@Suite("ChapterWindow")
struct ChapterWindowTests {

    @Test
    func cached() async throws {
        let source = FakePages()
        let window = ChapterWindow(source: source, order: [1, 2], limit: 3)

        let first = try await window.load(1)
        let second = try await window.load(1)

        #expect(first.pages == second.pages)
        #expect(first.pages.count == 3)
        #expect(await source.calls == [1])
    }

    @Test
    func singleFlight() async throws {
        let source = FakePages()
        let window = ChapterWindow(source: source, order: [1], limit: 3)

        async let first = window.load(1)
        async let second = window.load(1)
        let results = try await [first, second]

        #expect(results[0].pages == results[1].pages)
        #expect(await source.calls == [1])
    }

    @Test
    func noPages() async {
        let window = ChapterWindow(source: FakePages(empty: [7]), order: [7], limit: 3)

        await #expect(throws: ReaderError.noPages(7)) { try await window.load(7) }
    }

    @Test
    func evictsFurthest() async throws {
        let source = FakePages()
        let window = ChapterWindow(source: source, order: [1, 2, 3, 4, 5], limit: 3)
        await window.touch(1)
        _ = try await window.load(1)
        _ = try await window.load(2)
        _ = try await window.load(3)

        let load = try await window.load(5)

        #expect(load.evicted == 3)
    }

    @Test
    func tiePrefersBehind() async throws {
        let window = ChapterWindow(source: FakePages(), order: [1, 2, 3, 4, 5], limit: 3)
        await window.touch(3)
        _ = try await window.load(1)
        _ = try await window.load(3)
        _ = try await window.load(5)

        let load = try await window.load(4)

        #expect(load.evicted == 1)
    }

    @Test
    func underLimit() async throws {
        let window = ChapterWindow(source: FakePages(), order: [1, 2], limit: 3)
        _ = try await window.load(1)

        let load = try await window.load(2)

        #expect(load.evicted == nil)
    }

    @Test
    func evictRefetches() async throws {
        let source = FakePages()
        let window = ChapterWindow(source: source, order: [1], limit: 3)
        _ = try await window.load(1)
        await window.evict(1)

        _ = try await window.load(1)

        #expect(await source.calls == [1, 1])
    }

    @Test
    func clearKeeping() async throws {
        let source = FakePages()
        let window = ChapterWindow(source: source, order: [1, 2], limit: 3)
        _ = try await window.load(1)
        _ = try await window.load(2)
        await window.clear(keeping: 2)

        _ = try await window.load(1)
        _ = try await window.load(2)

        #expect(await source.calls == [1, 2, 1])
    }
}
