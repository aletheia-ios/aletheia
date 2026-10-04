//
//  LibraryFilterMenuTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Tagged
import Testing
@testable import aletheia

@Suite("LibraryFilterMenu")
struct LibraryFilterMenuTests {
    private let action = TagRecord.ID(rawValue: 1)
    private let actress = TagRecord.ID(rawValue: 2)
    private let removed = TagRecord.ID(rawValue: 99)
    private let source = SourceRecord.ID(rawValue: 5)

    private var tags: [LibraryViewModel.Option<TagRecord.ID>] {
        [.init(id: action, name: "Action"), .init(id: actress, name: "Actress")]
    }

    @Test
    func categoriesFixed() {
        let menu = LibraryFilterMenu(filter: LibraryFilter())

        let categories = menu.categories

        #expect(categories == [.status, .downloads, .publication, .rating])
        #expect(menu.refinements == [.publication, .rating])
    }

    @Test
    func categoriesWithOptions() {
        let menu = LibraryFilterMenu(filter: LibraryFilter(), tags: tags)

        let categories = menu.categories

        #expect(categories == [.status, .downloads, .tags, .publication, .rating])
    }

    @Test
    func categoriesKeepSelected() {
        var filter = LibraryFilter()
        filter.authors.set(AuthorRecord.ID(rawValue: 3), to: .included)
        let menu = LibraryFilterMenu(filter: filter)

        let categories = menu.categories

        #expect(categories.contains(.authors))
        #expect(menu.refinements.contains(.authors))
    }

    @Test
    func hitsEmpty() {
        let menu = LibraryFilterMenu(filter: LibraryFilter(), tags: tags)

        let result = menu.hits(for: "", limit: 60)

        #expect(result.hits.isEmpty)
        #expect(result.omitted == 0)
    }

    @Test
    func hitsLimited() {
        let menu = LibraryFilterMenu(filter: LibraryFilter(), tags: tags)

        let result = menu.hits(for: "act", limit: 1)

        #expect(result.hits.map(\.category) == [.tags])
        #expect(result.hits.first?.matches.map(\.label) == ["Action"])
        #expect(result.hits.first?.categoryMatches == false)
        #expect(result.omitted == 1)
    }

    @Test
    func hitsCategory() {
        let menu = LibraryFilterMenu(filter: LibraryFilter(), tags: tags)

        let result = menu.hits(for: "tags", limit: 60)

        #expect(result.hits.map(\.category) == [.tags])
        #expect(result.hits.first?.categoryMatches == true)
        #expect(result.hits.first?.matches.isEmpty == true)
    }

    @Test
    func hitsNone() {
        let menu = LibraryFilterMenu(filter: LibraryFilter(), tags: tags)

        let result = menu.hits(for: "zzzz", limit: 60)

        #expect(result.hits.isEmpty)
        #expect(result.omitted == 0)
    }

    @Test
    func choicesStatus() {
        var filter = LibraryFilter()
        filter.statuses.set(.reading, to: .included)
        filter.statuses.set(.dropped, to: .excluded)
        let menu = LibraryFilterMenu(filter: filter)

        let choices = menu.choices(for: .status)

        #expect(choices.map(\.id) == Status.ordered.map(AnyHashable.init))
        #expect(choices.map(\.state) == [.included, .off, .off, .off, .excluded])
        #expect(choices.last?.title == "Exclude \(Status.dropped.label)")
        #expect(choices.allSatisfy { $0.icon != nil })
        #expect(menu.active.map(\.id) == [AnyHashable(Status.reading), AnyHashable(Status.dropped)])
    }

    @Test
    func choicesSourceDetail() {
        let menu = LibraryFilterMenu(
            filter: LibraryFilter(),
            sources: [.init(id: source, name: "Alpha", count: 3, version: "1.2", hash: "abc1234")])

        let choices = menu.choices(for: .sources)

        #expect(choices.map(\.label) == ["Alpha"])
        #expect(choices.first?.detail == "3 series \u{B7} 1.2 \u{B7} abc1234")
    }

    @Test
    func choicesApply() {
        var filter = LibraryFilter()
        let menu = LibraryFilterMenu(filter: filter, tags: tags)
        let choice = menu.choices(for: .tags)[1]

        choice.apply(&filter, .excluded)

        #expect(filter.tags.excluded == [actress])
        #expect(filter.tags.included.isEmpty)
        #expect(choice.detail == nil)
    }

    @Test
    func countRemoved() {
        var filter = LibraryFilter()
        filter.tags.set(removed, to: .included)
        filter.tags.set(action, to: .excluded)
        let menu = LibraryFilterMenu(filter: filter, tags: tags)

        let count = filter.count(for: .tags)

        #expect(count == 2)
        #expect(menu.choices(for: .tags).filter { $0.state != .off }.count == 1)
    }

    @Test
    func countPerCategory() {
        var filter = LibraryFilter()
        filter.statuses.set(.reading, to: .included)
        filter.downloads.set(.downloaded, to: .excluded)
        filter.publications.set(.Ongoing, to: .included)
        filter.publications.set(.Hiatus, to: .excluded)
        filter.classifications.set(.Safe, to: .included)
        filter.tags.set(action, to: .included)
        filter.authors.set(AuthorRecord.ID(rawValue: 1), to: .included)
        filter.sources.set(source, to: .excluded)
        filter.trackers.set(.untracked, to: .included)

        let counts = LibraryFilterMenu.Category.allCases.map { filter.count(for: $0) }

        #expect(counts == [1, 1, 1, 2, 1, 1, 1, 1])
    }

    @Test
    func clearCategory() {
        var filter = LibraryFilter()
        filter.tags.set(action, to: .included)
        filter.statuses.set(.reading, to: .included)

        filter.clear(.tags)

        #expect(filter.tags.isEmpty)
        #expect(filter.statuses.included == [.reading])
        #expect(filter.count == 1)
    }
}
