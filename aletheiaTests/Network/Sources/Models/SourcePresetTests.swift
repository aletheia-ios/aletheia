//
//  SourcePresetTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Testing
@testable import aletheia

@Suite("SourcePreset")
struct SourcePresetTests {

    @Test
    func query() {
        let preset = SourcePreset(
            id: "popular", name: "Popular", order: 0,
            filters: [.select(id: "status", optionID: "done")],
            sort: SortSelection(optionID: "views"), route: "ranking")

        let query = preset.query()

        #expect(query.text == nil)
        #expect(query.filters == [.select(id: "status", optionID: "done")])
        #expect(query.sort == SortSelection(optionID: "views"))
        #expect(query.route == "ranking")
        #expect(query.cursor == nil)
    }

    @Test
    func cursor() {
        let preset = SourcePreset(id: "latest", name: "Latest", order: 0)

        let query = preset.query(cursor: "page-2")

        #expect(query.cursor == "page-2")
        #expect(query.filters.isEmpty)
        #expect(query.sort == nil)
        #expect(query.route == nil)
    }
}
