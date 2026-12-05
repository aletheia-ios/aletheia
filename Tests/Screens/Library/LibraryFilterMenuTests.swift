//
//  LibraryFilterMenuTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Tagged
import Testing

@testable import Aletheia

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

        #expect(categories == [.status, .chapters, .publication, .rating])
    }

    @Test
    func categoriesWithOptions() {
        let menu = LibraryFilterMenu(filter: LibraryFilter(), tags: tags)

        let categories = menu.categories

        #expect(categories == [.status, .chapters, .tags, .publication, .rating])
    }

    @Test
    func categoriesKeepSelected() {
        var filter = LibraryFilter()
        filter.authors.set(AuthorRecord.ID(rawValue: 3), to: .included)
        let menu = LibraryFilterMenu(filter: filter)

        let categories = menu.categories

        #expect(categories.contains(.authors))
        #expect(menu.categories(in: .people) == [.authors])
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
        #expect(
            menu.active.map(\.id) == [AnyHashable(Status.reading), AnyHashable(Status.dropped)])
    }

    @Test
    func choicesSourceCount() {
        let menu = LibraryFilterMenu(
            filter: LibraryFilter(),
            sources: [.init(id: source, name: "Alpha", count: 3, version: "1.2", hash: "abc1234")])

        let choices = menu.choices(for: .sources)

        #expect(choices.map(\.label) == ["Alpha"])
        #expect(choices.first?.count == 3)
    }

    @Test
    func choicesTally() {
        var tally = LibraryViewModel.Tally()
        tally.statuses = [.reading: 4]
        tally.downloaded = 2
        tally.unread = 5
        let menu = LibraryFilterMenu(filter: LibraryFilter(), tally: tally)

        let status = menu.choices(for: .status)
        let chapters = menu.choices(for: .chapters)

        #expect(status.first?.count == 4)
        #expect(status.first?.tint == Status.reading.tint)
        #expect(status.last?.count == 0)
        #expect(chapters.map(\.count) == [2, 5])
    }

    @Test
    func languagesNeedTwo() {
        let one = LibraryFilterMenu(
            filter: LibraryFilter(), languages: [.init(id: .english, name: "English")])
        let two = LibraryFilterMenu(
            filter: LibraryFilter(),
            languages: [.init(id: .english, name: "English"), .init(id: .korean, name: "Korean")])

        let hidden = one.categories(in: .origin)
        let shown = two.categories(in: .origin)

        #expect(!hidden.contains(.languages))
        #expect(shown.contains(.languages))
    }

    @Test
    func featuredTags() {
        let options: [LibraryViewModel.Option<TagRecord.ID>] = [
            .init(id: .init(rawValue: 1), name: "Zombies", count: 9),
            .init(id: .init(rawValue: 2), name: "Action", count: 1),
            .init(id: .init(rawValue: 3), name: "Drama", count: 5),
            .init(id: .init(rawValue: 4), name: "Comedy", count: 7),
        ]
        var filter = LibraryFilter()
        let before = LibraryFilterMenu(filter: filter, tags: options).featured(for: .tags, limit: 3)

        filter.tags.set(.init(rawValue: 3), to: .included)
        filter.tags.set(.init(rawValue: 2), to: .excluded)
        let after = LibraryFilterMenu(filter: filter, tags: options).featured(for: .tags, limit: 3)

        #expect(before.choices.map(\.label) == ["Comedy", "Drama", "Zombies"])
        #expect(before.total == 4)
        #expect(after.choices.map(\.label) == ["Action", "Comedy", "Drama", "Zombies"])
    }

    @Test
    func featuredAuthors() {
        let options: [LibraryViewModel.Option<AuthorRecord.ID>] = [
            .init(id: .init(rawValue: 1), name: "Abi", count: 1),
            .init(id: .init(rawValue: 2), name: "Pentagon", count: 4),
            .init(id: .init(rawValue: 3), name: "Fantera", count: 2),
        ]
        let menu = LibraryFilterMenu(filter: LibraryFilter(), authors: options)

        let featured = menu.featured(for: .authors, limit: 2)

        #expect(featured.choices.map(\.label) == ["Pentagon", "Fantera"])
    }

    @Test
    func rule() throws {
        var filter = LibraryFilter()
        filter.statuses.set(.reading, to: .included)
        filter.tags.set(action, to: .included)
        filter.tags.set(actress, to: .included)
        filter.tags.set(removed, to: .excluded)
        filter.matchAllTags = true
        filter.trackers.set(.untracked, to: .included)
        filter.progress.set(.unread, to: .included)
        let menu = LibraryFilterMenu(
            filter: filter,
            tags: [
                .init(id: action, name: "Action", reference: "Action"),
                .init(id: actress, name: "Actress", reference: "Actress"),
            ])

        let rule = try #require(menu.rule)

        guard case .group(let root) = rule else {
            Issue.record("expected a group")
            return
        }
        #expect(root.op == .all)

        let groups = root.children.compactMap { child -> RuleGroup? in
            if case .group(let group) = child { group } else { nil }
        }
        let fields = groups.map { group -> RuleField? in
            if case .condition(let condition) = group.children.first {
                condition.field
            } else {
                nil
            }
        }
        #expect(fields == [.status, .tag])
        #expect(groups.map(\.op) == [.any, .all])
        #expect(groups[1].children.count == 2)

        let conditions = root.children.compactMap { child -> RuleCondition? in
            if case .condition(let condition) = child { condition } else { nil }
        }
        #expect(conditions.map(\.field) == [.tracked, .unread])
        #expect(conditions.map(\.value) == [.flag(false), .number(1)])
    }

    @Test
    func ruleUnavailable() {
        var detached = LibraryFilter()
        detached.statuses.set(.reading, to: .included)
        detached.sources.set(LibraryFilter.detachedSource, to: .excluded)

        let empty = LibraryFilterMenu(filter: LibraryFilter()).rule
        let disconnected = LibraryFilterMenu(filter: detached).rule

        #expect(empty == nil)
        #expect(disconnected == nil)
    }

    @Test
    func choicesApply() {
        var filter = LibraryFilter()
        let menu = LibraryFilterMenu(filter: filter, tags: tags)
        let choice = menu.choices(for: .tags)[1]

        choice.apply(&filter, .excluded)

        #expect(filter.tags.excluded == [actress])
        #expect(filter.tags.included.isEmpty)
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
        filter.progress.set(.unread, to: .included)
        filter.collections.set(CollectionRecord.ID(rawValue: 1), to: .excluded)
        filter.scanlators.set(ScanlatorRecord.ID(rawValue: 1), to: .included)
        filter.languages.set(.english, to: .included)

        let counts = LibraryFilterMenu.Category.allCases.map { filter.count(for: $0) }
        let groups = LibraryFilterMenu.Group.allCases.map { filter.count(for: $0) }

        #expect(counts == [1, 2, 1, 1, 2, 1, 1, 1, 1, 1, 1])
        #expect(groups == [4, 4, 3, 2])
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
