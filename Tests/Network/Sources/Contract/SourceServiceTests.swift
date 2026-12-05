//
//  SourceServiceTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Testing

@testable import Aletheia

@Suite("SourceService")
struct SourceServiceTests {

    private let filters: [SourceFilter] = [
        .select(
            id: "rating", name: "Rating",
            options: [
                .init(id: "safe", name: "Safe"),
                .init(id: "spicy", name: "Spicy", sensitivity: .suggestive),
                .init(id: "explicit", name: "Explicit", sensitivity: .adult),
            ]),
        .multiSelect(
            id: "genres", name: "Genres",
            options: [
                .init(id: "action", name: "Action"),
                .init(id: "hentai", name: "Hentai", sensitivity: .adult),
            ],
            canExclude: true),
        .text(id: "author", name: "Author"),
    ]

    @Test
    func adultOnly() {
        let source = FakeSource(rating: .adult)

        let allowed = source.allowsAdult(for: SearchQuery())

        #expect(allowed)
    }

    @Test(arguments: [
        [FilterSelection.select(id: "rating", optionID: "explicit")],
        [.multiSelect(id: "genres", included: ["action", "hentai"], excluded: [])],
    ])
    func adultOptionTicked(selections: [FilterSelection]) {
        let source = FakeSource(filters: filters)

        let allowed = source.allowsAdult(for: SearchQuery(filters: selections))

        #expect(allowed)
    }

    @Test(arguments: [
        [FilterSelection](),
        [.select(id: "rating", optionID: "spicy")],
        [.multiSelect(id: "genres", included: ["action"], excluded: ["hentai"])],
        [.text(id: "author", value: "explicit")],
        [.select(id: "other", optionID: "explicit")],
    ])
    func adultOptionAbsent(selections: [FilterSelection]) {
        let source = FakeSource(filters: filters)

        let allowed = source.allowsAdult(for: SearchQuery(filters: selections))

        #expect(!allowed)
    }

    @Test
    func defaultSort() {
        let source = FakeSource(sort: .init(options: [], defaultSort: "popular"))

        let sort = source.resolvedSort(for: SearchQuery())

        #expect(sort == SortSelection(optionID: "popular"))
    }

    @Test
    func chosenSort() {
        let source = FakeSource(sort: .init(options: [], defaultSort: "popular"))

        let sort = source.resolvedSort(for: SearchQuery(sort: SortSelection(optionID: "latest")))

        #expect(sort == SortSelection(optionID: "latest"))
    }
}
