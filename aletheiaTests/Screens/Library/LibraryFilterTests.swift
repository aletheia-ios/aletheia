//
//  LibraryFilterTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Tagged
import Testing
@testable import aletheia

@Suite("TriSet")
struct TriSetTests {

    @Test
    func empty() {
        let set = TriSet<Int>()

        let single = set.matches(1)
        let none = set.matchesAny([])
        let many = set.matchesAny([1, 2])

        #expect(single)
        #expect(none)
        #expect(many)
    }

    @Test
    func included() {
        let set = TriSet<Int>(included: [1])

        let value = set.matches(1)
        let otherValue = set.matches(2)
        let overlapping = set.matchesAny([1, 2])
        let disjoint = set.matchesAny([2, 3])
        let none = set.matchesAny([])

        #expect(value)
        #expect(!otherValue)
        #expect(overlapping)
        #expect(!disjoint)
        #expect(!none)
    }

    @Test
    func excluded() {
        let set = TriSet<Int>(included: [1], excluded: [2])

        let excludedValue = set.matches(2)
        let containingExcluded = set.matchesAny([1, 2])
        let clean = set.matchesAny([1, 3])

        #expect(!excludedValue)
        #expect(!containingExcluded)
        #expect(clean)
    }

    @Test
    func setState() {
        var set = TriSet<Int>()

        set.set(1, to: .included)

        #expect(set.state(for: 1) == .included)

        set.set(1, to: .excluded)

        #expect(set.state(for: 1) == .excluded)
        #expect(set.included.isEmpty)

        set.set(1, to: .off)

        #expect(set.isEmpty)
    }
}

@Suite("TrackerFilter")
struct TrackerFilterTests {

    private func decode(_ raw: String) throws -> TrackerFilter {
        try JSONDecoder().decode([TrackerFilter].self, from: Data("[\"\(raw)\"]".utf8))[0]
    }

    @Test(arguments: [
            ("anilist", TrackerFilter.linked(.anilist)),
            ("myanimelist", .linked(.myAnimeList)),
            ("myAnimeList", .linked(.myAnimeList)),
            ("mangabaka", .linked(.mangaBaka)),
            ("untracked", .untracked),
        ])
    func decodes(raw: String, expected: TrackerFilter) throws {
        let filter = try decode(raw)

        #expect(filter == expected)
    }

    @Test
    func unknown() {
        #expect(throws: DecodingError.self) { try decode("kitsu") }
    }

    @Test(arguments: TrackerFilter.ordered)
    func roundTrip(filter: TrackerFilter) throws {
        let data = try JSONEncoder().encode([filter])
        let decoded = try JSONDecoder().decode([TrackerFilter].self, from: data)

        #expect(decoded == [filter])
    }

    @Test
    func matchesLinked() {
        let untrackedOnNone = TrackerFilter.untracked.matches([])
        let untrackedOnLinked = TrackerFilter.untracked.matches([.anilist])
        let linkedOnMatch = TrackerFilter.linked(.anilist).matches([.anilist, .mangaBaka])
        let linkedOnOther = TrackerFilter.linked(.anilist).matches([.myAnimeList])

        #expect(untrackedOnNone)
        #expect(!untrackedOnLinked)
        #expect(linkedOnMatch)
        #expect(!linkedOnOther)
    }
}

@Suite("LibraryFilter")
struct LibraryFilterTests {

    private func entry(
        status: Status = .reading,
        publication: Publication? = .Ongoing,
        classification: Classification? = .Safe,
        unreadCount: Int = 0
    ) -> LibraryViewModel.Entry {
        LibraryViewModel.Entry(
            id: SeriesRecord.ID(rawValue: 1), title: "Title", cover: nil, unreadCount: unreadCount,
            status: status, publication: publication, classification: classification,
            addedDate: .distantPast, updatedDate: .distantPast, lastReadDate: .distantPast)
    }

    private func matches(
        _ filter: LibraryFilter,
        tags: Set<TagRecord.ID> = [],
        sources: Set<SourceRecord.ID> = [],
        linked: Set<Tracker> = [],
        downloaded: Bool = false,
        collections: Set<CollectionRecord.ID> = [],
        scanlators: Set<ScanlatorRecord.ID> = [],
        languages: Set<LanguageCode> = []
    ) -> Bool {
        filter.matches(
            tagIDs: tags, authorIDs: [], sourceIDs: sources, linked: linked, downloaded: downloaded,
            collectionIDs: collections, scanlatorIDs: scanlators, languages: languages)
    }

    private let romance = TagRecord.ID(rawValue: 1)
    private let comedy = TagRecord.ID(rawValue: 2)
    private let drama = TagRecord.ID(rawValue: 3)

    @Test
    func decodesEmpty() throws {
        let filter = try JSONDecoder().decode(LibraryFilter.self, from: Data("{}".utf8))

        #expect(filter == LibraryFilter())
        #expect(!filter.isActive)
    }

    @Test
    func decodesPartial() throws {
        var expected = LibraryFilter()
        expected.statuses.set(.reading, to: .included)
        let data = try JSONEncoder().encode(expected)
        var object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        object.removeValue(forKey: "tags")
        let trimmed = try JSONSerialization.data(withJSONObject: object)

        let filter = try JSONDecoder().decode(LibraryFilter.self, from: trimmed)

        #expect(filter == expected)
        #expect(filter.count == 1)
    }

    @Test
    func emptyMatches() {
        let filter = LibraryFilter()

        let full = filter.matches(entry())
        let sparse = filter.matches(entry(publication: nil, classification: nil))

        #expect(full)
        #expect(sparse)
    }

    @Test
    func status() {
        var filter = LibraryFilter()
        filter.statuses.set(.reading, to: .excluded)

        let reading = filter.matches(entry(status: .reading))
        let paused = filter.matches(entry(status: .paused))

        #expect(!reading)
        #expect(paused)
    }

    @Test
    func missingPublication() {
        var filter = LibraryFilter()
        filter.publications.set(.Completed, to: .excluded)

        let missing = filter.matches(entry(publication: nil))
        let ongoing = filter.matches(entry(publication: .Ongoing))
        let completed = filter.matches(entry(publication: .Completed))

        #expect(!missing)
        #expect(ongoing)
        #expect(!completed)
    }

    @Test
    func missingClassification() {
        var filter = LibraryFilter()
        filter.classifications.set(.Safe, to: .included)

        let missing = filter.matches(entry(classification: nil))
        let safe = filter.matches(entry(classification: .Safe))
        let explicit = filter.matches(entry(classification: .Explicit))

        #expect(!missing)
        #expect(safe)
        #expect(!explicit)
    }

    @Test
    func downloads() {
        var filter = LibraryFilter()
        filter.downloads.set(.downloaded, to: .included)

        let includedHas = matches(filter, downloaded: true)
        let includedLacks = matches(filter, downloaded: false)

        #expect(includedHas)
        #expect(!includedLacks)

        filter.downloads.set(.downloaded, to: .excluded)
        let excludedHas = matches(filter, downloaded: true)
        let excludedLacks = matches(filter, downloaded: false)

        #expect(!excludedHas)
        #expect(excludedLacks)
    }

    @Test
    func detachedSource() {
        var filter = LibraryFilter()
        filter.sources.set(LibraryFilter.detachedSource, to: .included)

        let detached = matches(filter, sources: [LibraryFilter.detachedSource])
        let attached = matches(filter, sources: [SourceRecord.ID(rawValue: 1)])

        #expect(detached)
        #expect(!attached)
    }

    @Test
    func trackersIncluded() {
        var filter = LibraryFilter()
        filter.trackers.set(.linked(.anilist), to: .included)
        filter.trackers.set(.untracked, to: .included)

        let anilist = matches(filter, linked: [.anilist])
        let untracked = matches(filter, linked: [])
        let other = matches(filter, linked: [.myAnimeList])

        #expect(anilist)
        #expect(untracked)
        #expect(!other)
    }

    @Test
    func trackersExcluded() {
        var filter = LibraryFilter()
        filter.trackers.set(.untracked, to: .excluded)

        let untracked = matches(filter, linked: [])
        let linked = matches(filter, linked: [.mangaBaka])

        #expect(!untracked)
        #expect(linked)
    }

    @Test
    func countAndClear() {
        var filter = LibraryFilter()
        filter.statuses.set(.reading, to: .included)
        filter.tags.set(TagRecord.ID(rawValue: 1), to: .excluded)
        filter.trackers.set(.untracked, to: .included)

        let count = filter.count

        #expect(count == 3)

        filter.clear()

        #expect(filter == LibraryFilter())
    }

    @Test
    func unread() {
        var filter = LibraryFilter()
        filter.progress.set(.unread, to: .included)

        let includedHas = filter.matches(entry(unreadCount: 3))
        let includedLacks = filter.matches(entry(unreadCount: 0))

        #expect(includedHas)
        #expect(!includedLacks)

        filter.progress.set(.unread, to: .excluded)
        let excludedHas = filter.matches(entry(unreadCount: 3))
        let excludedLacks = filter.matches(entry(unreadCount: 0))

        #expect(!excludedHas)
        #expect(excludedLacks)
    }

    @Test
    func matchAllTags() {
        var filter = LibraryFilter()
        filter.tags.set(romance, to: .included)
        filter.tags.set(comedy, to: .included)

        let anyOne = matches(filter, tags: [romance])
        let anyBoth = matches(filter, tags: [romance, comedy])

        #expect(anyOne)
        #expect(anyBoth)

        filter.matchAllTags = true
        let allOne = matches(filter, tags: [romance])
        let allBoth = matches(filter, tags: [romance, comedy, drama])

        #expect(!allOne)
        #expect(allBoth)
    }

    @Test
    func matchAllExcluded() {
        var filter = LibraryFilter()
        filter.matchAllTags = true
        filter.tags.set(romance, to: .included)
        filter.tags.set(drama, to: .excluded)

        let clean = matches(filter, tags: [romance])
        let tainted = matches(filter, tags: [romance, drama])

        #expect(clean)
        #expect(!tainted)
    }

    @Test
    func collections() {
        var filter = LibraryFilter()
        let peak = CollectionRecord.ID(rawValue: 1)
        let slop = CollectionRecord.ID(rawValue: 2)
        filter.collections.set(slop, to: .excluded)

        let inside = matches(filter, collections: [peak, slop])
        let outside = matches(filter, collections: [peak])
        let none = matches(filter)

        #expect(!inside)
        #expect(outside)
        #expect(none)
    }

    @Test
    func scanlatorsAndLanguages() {
        var filter = LibraryFilter()
        let group = ScanlatorRecord.ID(rawValue: 7)
        filter.scanlators.set(group, to: .included)
        filter.languages.set(.english, to: .included)

        let both = matches(filter, scanlators: [group], languages: [.english, .korean])
        let wrongLanguage = matches(filter, scanlators: [group], languages: [.korean])
        let noGroup = matches(filter, languages: [.english])

        #expect(both)
        #expect(!wrongLanguage)
        #expect(!noGroup)
    }

    @Test
    func newFieldsRoundTrip() throws {
        var filter = LibraryFilter()
        filter.progress.set(.unread, to: .included)
        filter.matchAllTags = true
        filter.collections.set(CollectionRecord.ID(rawValue: 1), to: .excluded)
        filter.scanlators.set(ScanlatorRecord.ID(rawValue: 2), to: .included)
        filter.languages.set(.japanese, to: .included)

        let decoded = try JSONDecoder().decode(LibraryFilter.self, from: JSONEncoder().encode(filter))
        filter.clear()

        #expect(decoded.count == 4)
        #expect(decoded.matchAllTags)
        #expect(decoded.languages.included == [.japanese])
        #expect(filter == LibraryFilter())
    }
}
