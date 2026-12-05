//
//  SourceFiltersTests.swift
//  Tests
//
//  Created by Angelo Carasig on 17/10/2026.
//

import Foundation
import Testing

@testable import Aletheia

@Suite("SourceFilters")
struct SourceFiltersTests {
    private let filters: [SourceFilter] = [
        .multiSelect(
            id: "tag", name: "Tags",
            options: [
                .init(id: "action", name: "Action"),
                .init(id: "adult", name: "Adult", sensitivity: .adult),
            ],
            canExclude: true),
        .text(id: "author", name: "Author"),
    ]

    private func file(_ contents: Data) throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("SourceFiltersTests-\(UUID().uuidString).json")
        try contents.write(to: url)
        return url
    }

    @Test
    func unread() throws {
        let url = try file(JSONEncoder().encode(filters))
        defer { try? FileManager.default.removeItem(at: url) }

        let lazy = SourceFilters(contentsOf: url)

        #expect(lazy.loaded == nil)
    }

    @Test
    func cached() throws {
        let url = try file(JSONEncoder().encode(filters))
        let lazy = SourceFilters(contentsOf: url)

        let first = lazy.all
        try FileManager.default.removeItem(at: url)
        let second = try lazy.load()

        #expect(first == filters)
        #expect(second == filters)
        #expect(lazy.loaded == filters)
    }

    @Test
    func prepared() async throws {
        let url = try file(JSONEncoder().encode(filters))
        defer { try? FileManager.default.removeItem(at: url) }
        let lazy = SourceFilters(contentsOf: url)

        let result = await lazy.prepared()

        #expect(result == filters)
        #expect(lazy.loaded == filters)
    }

    @Test
    func damaged() throws {
        let url = try file(Data(#"[{"kind": "select"}]"#.utf8))
        defer { try? FileManager.default.removeItem(at: url) }
        let lazy = SourceFilters(contentsOf: url)

        let error = #expect(throws: PackageError.self) { try lazy.load() }
        let all = lazy.all

        guard case .badManifest? = error else {
            Issue.record("expected badManifest, got \(String(describing: error))")
            return
        }
        #expect(all.isEmpty)
        #expect(lazy.loaded == [])
    }

    @Test
    func equality() throws {
        let url = try file(JSONEncoder().encode(filters))
        defer { try? FileManager.default.removeItem(at: url) }

        let memory = SourceFilters(filters)
        let disk = SourceFilters(contentsOf: url)

        #expect(memory == disk)
        #expect(memory.hashValue == disk.hashValue)
        #expect(memory != SourceFilters([]))
    }
}
