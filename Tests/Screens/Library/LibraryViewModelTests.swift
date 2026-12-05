//
//  LibraryViewModelTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import GRDB
import Tagged
import Testing

@testable import Aletheia

@MainActor
@Suite("LibraryViewModel")
final class LibraryViewModelTests {
    private let suiteName = "moe.aletheia.tests.\(UUID())"
    private let defaults: UserDefaults

    init() {
        defaults = UserDefaults(suiteName: suiteName)!
    }

    deinit {
        defaults.removePersistentDomain(forName: suiteName)
    }

    private struct Library {
        let solo: SeriesRecord.ID
        let omniscient: SeriesRecord.ID
        let tower: SeriesRecord.ID
        let alpha: SourceRecord.ID
        let beta: SourceRecord.ID
        let action: TagRecord.ID
        let fantasy: TagRecord.ID
        let chugong: AuthorRecord.ID
    }

    private func model(_ client: DatabaseClient) -> LibraryViewModel {
        let registry = Seed.registry(client)
        return LibraryViewModel(
            database: client,
            assets: Compositor.Assets(
                database: client, registry: registry, network: NetworkService()),
            registry: registry,
            privacy: Compositor.Privacy(),
            defaults: defaults
        )
    }

    private func seed(_ client: DatabaseClient) async throws -> Library {
        try await client.writer.write { db in
            let alpha = try Seed.source("moe.test.alpha", in: db)
            let beta = try Seed.source("moe.test.beta", in: db)

            let solo = try Seed.series(
                title: "Solo Leveling",
                configure: {
                    $0.status = .reading
                    $0.addedDate = Date(timeIntervalSince1970: 3)
                }, in: db)
            let omniscient = try Seed.series(
                title: "Omniscient Reader",
                configure: {
                    $0.addedDate = Date(timeIntervalSince1970: 2)
                }, in: db)
            let tower = try Seed.series(
                title: "Tower of God",
                configure: {
                    $0.addedDate = Date(timeIntervalSince1970: 1)
                }, in: db)
            let outside = try Seed.series(title: "Outside Story", inLibrary: false, in: db)

            let soloOrigin = try Seed.origin("solo", series: solo, source: alpha, in: db)
            try Seed.chapter(1, origin: soloOrigin, path: "chapters/1", in: db)
            let omniscientOrigin = try Seed.origin(
                "omniscient", series: omniscient, source: beta, in: db)
            try Seed.chapter(1, origin: omniscientOrigin, in: db)
            try Seed.origin("tower", series: tower, source: nil, in: db)
            try Seed.origin("outside", series: outside, source: alpha, in: db)

            let action = try #require(try TagRecord.attach("Action", to: solo.id!, in: db))
            try TagRecord.attach("Action", to: tower.id!, in: db)
            let fantasy = try #require(try TagRecord.attach("Fantasy", to: omniscient.id!, in: db))
            try TagRecord.attach("Romance", to: outside.id!, in: db)

            let chugong = try #require(try AuthorRecord.attach("Chugong", to: solo.id!, in: db))
            try AuthorRecord.attach("Sing Shong", to: omniscient.id!, in: db)
            try AuthorRecord.attach("Nobody", to: outside.id!, in: db)

            var link = SeriesTrackerRecord(
                seriesId: solo.id!, tracker: .anilist, remoteId: 1, remoteTitle: "Solo Leveling")
            try link.insert(db)

            return Library(
                solo: solo.id!, omniscient: omniscient.id!, tower: tower.id!, alpha: alpha.id!,
                beta: beta.id!, action: action, fantasy: fantasy, chugong: chugong)
        }
    }

    private func prepared() async throws -> (LibraryViewModel, Library, DatabaseClient) {
        let client = try DatabaseClient(inMemory: ())
        let library = try await seed(client)
        return (model(client), library, client)
    }

    private func loaded() async throws -> (LibraryViewModel, Library, DatabaseClient) {
        let (vm, library, client) = try await prepared()
        await vm.load()
        return (vm, library, client)
    }

    private func ids(_ vm: LibraryViewModel) -> Set<SeriesRecord.ID> {
        Set(vm.filtered.map(\.id))
    }

    private func collections(_ client: DatabaseClient) throws -> [CollectionRecord] {
        try client.reader.read { db in
            try CollectionRecord.order(CollectionRecord.Columns.order.asc).fetchAll(db)
        }
    }

    @Test
    func loadEntries() async throws {
        let (vm, library, _) = try await prepared()

        await vm.load()

        #expect(vm.entries.map(\.id) == [library.solo, library.omniscient, library.tower])
        #expect(vm.entries.map(\.title) == ["Solo Leveling", "Omniscient Reader", "Tower of God"])
        #expect(vm.failure == nil)
        #expect(!vm.isLoading)
        #expect(!vm.isEmpty)
    }

    @Test
    func loadVocabularies() async throws {
        let (vm, library, _) = try await prepared()

        await vm.load()

        #expect(vm.tags.map(\.name) == ["Action", "Fantasy"])
        #expect(vm.tags.map(\.id) == [library.action, library.fantasy])
        #expect(vm.authors.map(\.name) == ["Chugong", "Sing Shong"])
    }

    @Test
    func loadSources() async throws {
        let (vm, library, _) = try await prepared()

        await vm.load()

        #expect(
            vm.sources.map(\.id) == [library.alpha, library.beta, LibraryFilter.detachedSource])
        #expect(vm.sources.map(\.name) == ["moe.test.alpha", "moe.test.beta", "Disconnected"])
        #expect(vm.sources.map(\.count) == [1, 1, 1])
    }

    @Test
    func loadTrackers() async throws {
        let (vm, _, _) = try await prepared()

        await vm.load()

        #expect(vm.trackers.map(\.id) == TrackerFilter.ordered)
        #expect(vm.trackers.first { $0.id == .linked(.anilist) }?.count == 1)
        #expect(vm.trackers.first { $0.id == .linked(.myAnimeList) }?.count == 0)
        #expect(vm.trackers.first { $0.id == .untracked }?.count == 2)
    }

    @Test
    func loadNoTrackers() async throws {
        let client = try DatabaseClient(inMemory: ())
        _ = try await client.writer.write { db in
            try Seed.series(title: "Solo Leveling", in: db)
        }
        let vm = model(client)

        await vm.load()

        #expect(vm.entries.count == 1)
        #expect(vm.trackers.isEmpty)
        #expect(vm.sources.map(\.id) == [LibraryFilter.detachedSource])
        #expect(vm.sources.first?.count == 0)
    }

    @Test
    func loadEmpty() async throws {
        let client = try DatabaseClient(inMemory: ())
        let vm = model(client)

        await vm.load()

        #expect(vm.isEmpty)
        #expect(vm.tags.isEmpty)
        #expect(vm.sources.isEmpty)
        #expect(vm.sections.isEmpty)
    }

    @Test
    func filterTag() async throws {
        let (vm, library, _) = try await loaded()

        vm.filter.tags.set(library.action, to: .included)
        let included = ids(vm)
        vm.filter.tags.set(library.action, to: .excluded)
        let excluded = ids(vm)

        #expect(included == [library.solo, library.tower])
        #expect(excluded == [library.omniscient])
        #expect(vm.isFiltered)
    }

    @Test
    func filterAuthor() async throws {
        let (vm, library, _) = try await loaded()

        vm.filter.authors.set(library.chugong, to: .included)
        let included = ids(vm)
        vm.filter.authors.set(library.chugong, to: .excluded)
        let excluded = ids(vm)

        #expect(included == [library.solo])
        #expect(excluded == [library.omniscient, library.tower])
    }

    @Test
    func filterSource() async throws {
        let (vm, library, _) = try await loaded()

        vm.filter.sources.set(library.alpha, to: .included)
        let included = ids(vm)
        vm.filter.sources.set(library.alpha, to: .off)
        vm.filter.sources.set(library.beta, to: .excluded)
        let excluded = ids(vm)

        #expect(included == [library.solo])
        #expect(excluded == [library.solo, library.tower])
    }

    @Test
    func filterDetached() async throws {
        let (vm, library, _) = try await loaded()

        vm.filter.sources.set(LibraryFilter.detachedSource, to: .included)

        #expect(ids(vm) == [library.tower])
    }

    @Test
    func filterTracker() async throws {
        let (vm, library, _) = try await loaded()

        vm.filter.trackers.set(.linked(.anilist), to: .included)
        let linked = ids(vm)
        vm.filter.trackers.set(.linked(.anilist), to: .off)
        vm.filter.trackers.set(.untracked, to: .included)
        let untracked = ids(vm)
        vm.filter.trackers.set(.untracked, to: .excluded)
        let tracked = ids(vm)

        #expect(linked == [library.solo])
        #expect(untracked == [library.omniscient, library.tower])
        #expect(tracked == [library.solo])
    }

    @Test
    func filterDownloads() async throws {
        let (vm, library, _) = try await loaded()

        vm.filter.downloads.set(.downloaded, to: .included)
        let included = ids(vm)
        vm.filter.downloads.set(.downloaded, to: .excluded)
        let excluded = ids(vm)

        #expect(included == [library.solo])
        #expect(excluded == [library.omniscient, library.tower])
    }

    @Test
    func filterStatus() async throws {
        let (vm, library, _) = try await loaded()

        vm.filter.statuses.set(.reading, to: .included)

        #expect(ids(vm) == [library.solo])
    }

    @Test
    func searchTitle() async throws {
        let (vm, library, _) = try await loaded()
        vm.searchText = "solo"

        await vm.search()

        #expect(ids(vm) == [library.solo])
        #expect(vm.isFiltered)
    }

    @Test
    func searchTag() async throws {
        let (vm, library, _) = try await loaded()
        vm.searchText = "fantasy"

        await vm.search()

        #expect(ids(vm) == [library.omniscient])
    }

    @Test
    func searchNoMatch() async throws {
        let (vm, _, _) = try await loaded()
        vm.searchText = "zzzz"

        await vm.search()

        #expect(vm.filtered.isEmpty)
        #expect(vm.sections.isEmpty)
    }

    @Test
    func searchCleared() async throws {
        let (vm, _, _) = try await loaded()
        vm.searchText = "solo"
        await vm.search()

        vm.searchText = "   "
        await vm.search()

        #expect(vm.filtered.count == 3)
    }

    @Test
    func searchWithFilter() async throws {
        let (vm, library, _) = try await loaded()
        vm.searchText = "o"
        await vm.search()
        let searched = ids(vm)

        vm.filter.tags.set(library.action, to: .included)

        #expect(searched == [library.omniscient, library.tower])
        #expect(ids(vm) == [library.tower])
    }

    @Test
    func sections() async throws {
        let client = try DatabaseClient(inMemory: ())
        let library = try await seed(client)
        try await client.writer.write { db in
            let favourites = try Seed.collection("Favourites", in: db)
            try Seed.member(
                try #require(try SeriesRecord.fetchOne(db, key: library.solo.rawValue)),
                of: favourites, in: db)
            try Seed.member(
                try #require(try SeriesRecord.fetchOne(db, key: library.omniscient.rawValue)),
                of: favourites, in: db)
            var empty = try Seed.collection("Empty", in: db)
            empty.order = 1
            try empty.update(db)
        }
        let vm = model(client)

        await vm.load()

        #expect(
            vm.sections.map(\.id) == [
                .uncategorized, .collection(vm.collections[0].id),
                .collection(vm.collections[1].id),
            ])
        #expect(vm.sections.map(\.name) == ["Uncategorised", "Favourites", "Empty"])
        #expect(vm.sections[0].entries.map(\.id) == [library.tower])
        #expect(Set(vm.sections[1].entries.map(\.id)) == [library.solo, library.omniscient])
        #expect(vm.sections[2].entries.isEmpty)
        #expect(vm.sections.map(\.total) == [1, 2, 0])
    }

    @Test
    func sectionFilteredEmpty() async throws {
        let client = try DatabaseClient(inMemory: ())
        let library = try await seed(client)
        try await client.writer.write { db in
            let favourites = try Seed.collection("Favourites", in: db)
            try Seed.member(
                try #require(try SeriesRecord.fetchOne(db, key: library.solo.rawValue)),
                of: favourites, in: db)
        }
        let vm = model(client)
        await vm.load()

        vm.filter.tags.set(library.fantasy, to: .included)

        #expect(vm.sections.map(\.name) == ["Uncategorised", "Favourites"])
        #expect(vm.sections[0].entries.map(\.id) == [library.omniscient])
        #expect(vm.sections[1].entries.isEmpty)
        #expect(vm.sections[1].total == 1)
    }

    @Test
    func sectionFilteredOut() async throws {
        let client = try DatabaseClient(inMemory: ())
        let library = try await seed(client)
        try await client.writer.write { db in
            let favourites = try Seed.collection("Favourites", in: db)
            try Seed.member(
                try #require(try SeriesRecord.fetchOne(db, key: library.omniscient.rawValue)),
                of: favourites, in: db)
            try Seed.collection("Empty", in: db)
            let reading = try Seed.collection("Reading", in: db)
            try Seed.member(
                try #require(try SeriesRecord.fetchOne(db, key: library.solo.rawValue)),
                of: reading, in: db)
        }
        let vm = model(client)
        await vm.load()
        let unfiltered = vm.sections.map(\.isFilteredOut)

        vm.filter.statuses.set(.reading, to: .included)

        #expect(unfiltered == [false, false, false, false])
        #expect(vm.sections.map(\.name) == ["Uncategorised", "Empty", "Favourites", "Reading"])
        #expect(vm.sections.map(\.entries.isEmpty) == [true, true, true, false])
        #expect(vm.sections.map(\.isFilteredOut) == [true, false, true, false])
    }

    @Test
    func sectionFiltered() async throws {
        let client = try DatabaseClient(inMemory: ())
        let library = try await seed(client)
        try await client.writer.write { db in
            let favourites = try Seed.collection("Favourites", in: db)
            try Seed.member(
                try #require(try SeriesRecord.fetchOne(db, key: library.omniscient.rawValue)),
                of: favourites, in: db)
        }
        let vm = model(client)
        await vm.load()
        let unfiltered = vm.sections.map(\.isFiltered)

        vm.filter.statuses.set(.reading, to: .included)

        let favourites = try #require(vm.sections.first { $0.name == "Favourites" })
        #expect(unfiltered.allSatisfy { !$0 })
        #expect(favourites.isFiltered)
        #expect(favourites.entries.isEmpty)
        #expect(favourites.total == 1)
    }

    @Test
    func clearFilters() async throws {
        let (vm, library, _) = try await loaded()
        vm.searchText = "solo"
        vm.filter.tags.set(library.action, to: .included)

        vm.clearFilters()

        #expect(vm.searchText.isEmpty)
        #expect(!vm.filter.isActive)
        #expect(!vm.isFiltered)
    }

    @Test
    func sectionLocked() async throws {
        let client = try DatabaseClient(inMemory: ())
        let library = try await seed(client)
        try await client.writer.write { db in
            var hidden = try Seed.collection("Hidden", in: db)
            hidden.requiresFaceId = true
            try hidden.update(db)
            try Seed.member(
                try #require(try SeriesRecord.fetchOne(db, key: library.omniscient.rawValue)),
                of: hidden, in: db)
            let open = try Seed.collection("Open", in: db)
            try Seed.member(
                try #require(try SeriesRecord.fetchOne(db, key: library.solo.rawValue)), of: open,
                in: db)
        }
        let vm = model(client)

        await vm.load()

        let hidden = try #require(vm.sections.first { $0.name == "Hidden" })
        let open = try #require(vm.sections.first { $0.name == "Open" })
        #expect(hidden.isLocked)
        #expect(hidden.entries.map(\.id) == [library.omniscient])
        #expect(!open.isLocked)
        #expect(vm.blurredSeriesIds == [library.omniscient])
    }

    @Test
    func persistence() async throws {
        let client = try DatabaseClient(inMemory: ())
        let library = try await seed(client)
        let vm = model(client)

        vm.sort = .title
        vm.ascending = true
        vm.filter.tags.set(library.action, to: .excluded)
        let restored = model(client)

        #expect(defaults.string(forKey: Preferences.Key.librarySort) == LibrarySort.title.rawValue)
        #expect(restored.sort == .title)
        #expect(restored.ascending)
        #expect(restored.filter.tags.excluded == [library.action])
    }

    @Test
    func persistenceDefaults() throws {
        let client = try DatabaseClient(inMemory: ())

        let vm = model(client)

        #expect(vm.sort == Preferences.Default.librarySort)
        #expect(vm.ascending == Preferences.Default.librarySortAscending)
        #expect(!vm.filter.isActive)
    }

    @Test
    func persistenceRemovedOption() throws {
        let client = try DatabaseClient(inMemory: ())
        let stored =
            #"{"trackers":{"included":["kitsu"],"excluded":[]},"statuses":{"included":["reading"],"excluded":[]}}"#
        defaults.set(Data(stored.utf8), forKey: Preferences.Key.libraryFilter)
        defaults.set("removed", forKey: Preferences.Key.librarySort)

        let vm = model(client)

        #expect(vm.filter.trackers.isEmpty)
        #expect(vm.filter.statuses.included == [.reading])
        #expect(vm.sort == Preferences.Default.librarySort)
    }

    @Test
    func persistenceMissingField() throws {
        let client = try DatabaseClient(inMemory: ())
        let stored = #"{"statuses":{"included":["reading"],"excluded":[]}}"#
        defaults.set(Data(stored.utf8), forKey: Preferences.Key.libraryFilter)

        let vm = model(client)

        #expect(vm.filter.statuses.included == [.reading])
        #expect(vm.filter.count == 1)
    }

    @Test
    func persistenceClearedFilter() throws {
        let client = try DatabaseClient(inMemory: ())
        let vm = model(client)
        vm.filter.statuses.included = [.reading]
        #expect(defaults.data(forKey: Preferences.Key.libraryFilter) != nil)

        vm.filter = LibraryFilter()

        #expect(defaults.data(forKey: Preferences.Key.libraryFilter) == nil)
    }

    @Test
    func persistenceStoredEmptyFilter() throws {
        let client = try DatabaseClient(inMemory: ())
        let stored = try JSONEncoder().encode(LibraryFilter())
        defaults.set(stored, forKey: Preferences.Key.libraryFilter)

        let vm = model(client)

        #expect(!vm.filter.isActive)
        #expect(defaults.data(forKey: Preferences.Key.libraryFilter) == nil)
    }

    @Test
    func createCollection() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            var first = try Seed.collection("First", in: db)
            first.order = 4
            try first.update(db)
        }
        let vm = model(client)
        await vm.load()

        await vm.createCollection(
            CollectionForm.Draft(
                name: "Later", description: "notes", hideFromHome: true, requiresFaceId: true))

        let rows = try collections(client)
        #expect(rows.map(\.name) == ["First", "Later"])
        #expect(rows[1].order == 5)
        #expect(rows[1].description == "notes")
        #expect(rows[1].hideFromHome)
        #expect(rows[1].requiresFaceId)
        #expect(vm.collections.map(\.name) == ["First", "Later"])
        #expect(!vm.isSaving)
    }

    @Test
    func createCollectionFails() async throws {
        let (vm, _, client) = try await loaded()

        await vm.createCollection(
            CollectionForm.Draft(
                name: "Library", description: nil, hideFromHome: false, requiresFaceId: false))

        #expect(vm.actionFailure?.title == "Couldn't Create Collection")
        #expect(vm.failure == nil)
        #expect(vm.entries.count == 3)
        #expect(try collections(client).isEmpty)
    }

    @Test
    func setSortCollection() async throws {
        let client = try DatabaseClient(inMemory: ())
        let library = try await seed(client)
        try await client.writer.write { db in
            let favourites = try Seed.collection("Favourites", in: db)
            try Seed.member(
                try #require(try SeriesRecord.fetchOne(db, key: library.solo.rawValue)),
                of: favourites, in: db)
            try Seed.member(
                try #require(try SeriesRecord.fetchOne(db, key: library.tower.rawValue)),
                of: favourites, in: db)
        }
        let vm = model(client)
        await vm.load()
        let section = try #require(vm.sections.first { $0.collectionId != nil })

        await vm.setSort(.title, ascending: true, for: section)

        let row = try #require(try collections(client).first)
        #expect(row.sort == .title)
        #expect(row.sortAscending)
        #expect(vm.sort == Preferences.Default.librarySort)
        #expect(defaults.object(forKey: Preferences.Key.librarySort) == nil)
        let updated = try #require(vm.sections.first { $0.collectionId != nil })
        #expect(updated.entries.map(\.title) == ["Solo Leveling", "Tower of God"])
    }

    @Test
    func setSortUncategorized() async throws {
        let (vm, _, client) = try await loaded()
        let section = try #require(vm.sections.first)

        await vm.setSort(.title, ascending: true, for: section)

        #expect(section.id == .uncategorized)
        #expect(vm.sort == .title)
        #expect(vm.ascending)
        #expect(defaults.string(forKey: Preferences.Key.librarySort) == LibrarySort.title.rawValue)
        #expect(defaults.bool(forKey: Preferences.Key.librarySortAscending))
        #expect(
            vm.sections[0].entries.map(\.title) == [
                "Omniscient Reader", "Solo Leveling", "Tower of God",
            ])
        #expect(try collections(client).isEmpty)
    }

    @Test
    func reorderCollections() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            for (index, name) in ["A", "B", "C"].enumerated() {
                var collection = try Seed.collection(name, in: db)
                collection.order = index
                try collection.update(db)
            }
        }
        let vm = model(client)
        await vm.load()
        let ids = vm.collections.map(\.id)

        await vm.reorderCollections([ids[2], ids[0], ids[1]])

        let rows = try collections(client)
        #expect(rows.map(\.name) == ["C", "A", "B"])
        #expect(rows.map(\.order) == [0, 1, 2])
        #expect(vm.collections.map(\.name) == ["C", "A", "B"])
    }

    @Test
    func deleteCollection() async throws {
        let client = try DatabaseClient(inMemory: ())
        let library = try await seed(client)
        try await client.writer.write { db in
            let favourites = try Seed.collection("Favourites", in: db)
            try Seed.member(
                try #require(try SeriesRecord.fetchOne(db, key: library.solo.rawValue)),
                of: favourites, in: db)
        }
        let vm = model(client)
        await vm.load()
        let id = try #require(vm.collections.first?.id)

        await vm.deleteCollection(id)

        #expect(try collections(client).isEmpty)
        #expect(vm.collections.isEmpty)
        #expect(
            try await client.reader.read { db in try SeriesCollectionRecord.fetchCount(db) } == 0)
        #expect(
            try await client.reader.read { db in
                try SeriesRecord.fetchOne(db, key: library.solo.rawValue)?.inLibrary
            } == true)
        #expect(vm.sections.map(\.id) == [.uncategorized])
        #expect(vm.sections[0].entries.count == 3)
    }

    @Test
    func markAllRead() async throws {
        let client = try DatabaseClient(inMemory: ())
        let library = try await seed(client)
        try await client.writer.write { db in
            let origin = try #require(
                try OriginRecord.filter(OriginRecord.Columns.seriesId == library.solo.rawValue)
                    .fetchOne(db))
            try Seed.chapter(2, origin: origin, progress: 1, in: db)
        }
        let vm = model(client)
        await vm.load()
        let section = try #require(vm.sections.first)
        let unread = section.entries.count { $0.unreadCount > 0 }

        await vm.markAllRead(section)

        let progress = try await client.reader.read { db in
            try ChapterRecord.fetchAll(db).map(\.progress)
        }
        #expect(unread == 2)
        #expect(vm.entries.allSatisfy { $0.unreadCount == 0 })
        #expect(progress.allSatisfy { $0 == 1 })
        #expect(vm.actionFailure == nil)
    }

    @Test
    func scanlatorsAndLanguages() async throws {
        let client = try DatabaseClient(inMemory: ())
        let library = try await seed(client)
        try await client.writer.write { db in
            let origin = try #require(
                try OriginRecord.filter(
                    OriginRecord.Columns.seriesId == library.omniscient.rawValue
                ).fetchOne(db))
            try Seed.chapter(2, origin: origin, scanlator: "Reset", language: .korean, in: db)
        }
        let vm = model(client)
        await vm.load()
        let reset = try #require(vm.scanlators.first { $0.name == "Reset" }?.id)

        vm.filter.scanlators.set(reset, to: .included)
        let byGroup = ids(vm)

        vm.filter.clear()
        vm.filter.languages.set(.korean, to: .excluded)
        let withoutKorean = ids(vm)

        #expect(vm.scanlators.map(\.name) == ["Group", "Reset"])
        #expect(vm.scanlators.map(\.count) == [2, 1])
        #expect(vm.languages.map(\.id) == [.english, .korean])
        #expect(vm.languages.map(\.count) == [2, 1])
        #expect(byGroup == [library.omniscient])
        #expect(withoutKorean == [library.solo, library.tower])
    }

    @Test
    func tagCounts() async throws {
        let (vm, _, _) = try await loaded()

        #expect(vm.tags.map(\.count) == [2, 1])
        #expect(vm.tags.map(\.reference) == ["Action", "Fantasy"])
        #expect(vm.tally.downloaded == 1)
        #expect(vm.tally.unread == vm.entries.count { $0.unreadCount > 0 })
    }

    @Test
    func filterCollection() async throws {
        let client = try DatabaseClient(inMemory: ())
        let library = try await seed(client)
        try await client.writer.write { db in
            let favourites = try Seed.collection("Favourites", in: db)
            try Seed.member(
                try #require(try SeriesRecord.fetchOne(db, key: library.solo.rawValue)),
                of: favourites, in: db)
        }
        let vm = model(client)
        await vm.load()
        let favourites = try #require(vm.collectionOptions.first)

        vm.filter.collections.set(favourites.id, to: .excluded)

        #expect(favourites.name == "Favourites")
        #expect(favourites.count == 1)
        #expect(ids(vm) == [library.omniscient, library.tower])
    }

    @Test
    func createSmartCollection() async throws {
        let (vm, library, client) = try await loaded()
        vm.filter.tags.set(library.action, to: .included)
        let rule = try #require(LibraryFilterMenu(filter: vm.filter, tags: vm.tags).rule)
        let draft = CollectionForm.Draft(
            name: "Action", description: nil, hideFromHome: false, requiresFaceId: false)

        let frozen = await vm.createSmartCollection(draft, rule: rule)

        let record = try #require(try collections(client).first)
        let members = try await client.reader.read { db in
            try SeriesCollectionRecord.filter(
                SeriesCollectionRecord.Columns.collectionId == record.id!.rawValue
            )
            .fetchAll(db).map(\.seriesId)
        }
        #expect(frozen == [])
        #expect(record.name == "Action")
        #expect(record.ruleEnabled)
        #expect(Rule.decode(record.rule) == rule)
        #expect(Set(members) == [library.solo, library.tower])
        #expect(vm.collections.map(\.name) == ["Action"])
    }

    private func members(of collection: CollectionRecord.ID, _ client: DatabaseClient) throws
        -> [SeriesCollectionRecord]
    {
        try client.reader.read { db in
            try SeriesCollectionRecord
                .filter(SeriesCollectionRecord.Columns.collectionId == collection)
                .order(SeriesCollectionRecord.Columns.order.asc)
                .fetchAll(db)
        }
    }

    @Test
    func selectAll() async throws {
        let client = try DatabaseClient(inMemory: ())
        let library = try await seed(client)
        try await client.writer.write { db in
            var hidden = try Seed.collection("Hidden", in: db)
            hidden.requiresFaceId = true
            try hidden.update(db)
            try Seed.member(
                try #require(try SeriesRecord.fetchOne(db, key: library.omniscient.rawValue)),
                of: hidden, in: db)
            let open = try Seed.collection("Open", in: db)
            try Seed.member(
                try #require(try SeriesRecord.fetchOne(db, key: library.solo.rawValue)), of: open,
                in: db)
        }
        let vm = model(client)
        await vm.load()

        vm.toggleSelecting()
        vm.toggleSelectAll()
        let all = vm.selection
        let targets = vm.targets(for: [library.solo, library.tower])
        vm.toggleSelectAll()

        #expect(all == [library.solo, library.tower])
        #expect(targets.map(\.name) == ["Open"])
        #expect(targets.map(\.holding) == [1])
        #expect(vm.selection == [])
    }

    @Test
    func refreshWhileSelecting() async throws {
        let (vm, library, client) = try await loaded()
        vm.toggleSelecting()
        vm.select(library.solo, true)
        vm.select(library.tower, true)
        let before = try #require(vm.entries.first { $0.id == library.solo }?.unreadCount)

        try await client.writer.write { db in
            let origin = try #require(
                try OriginRecord.filter(OriginRecord.Columns.seriesId == library.solo.rawValue)
                    .fetchOne(db))
            try Seed.chapter(2, origin: origin, in: db)
        }
        await vm.load()

        #expect(vm.selection == [library.solo, library.tower])
        #expect(vm.entries.first { $0.id == library.solo }?.unreadCount == before + 1)
    }

    @Test
    func smartTargets() async throws {
        let client = try DatabaseClient(inMemory: ())
        let library = try await seed(client)
        let rule = Rule.condition(
            RuleCondition(field: .tag, comparator: .is, value: .reference("Action")))
        try await client.writer.write { db in
            try Seed.collection("Plain", in: db)
            try Seed.collection("Smart", rule: rule, in: db)
            try Seed.collection("Paused", rule: rule, ruleEnabled: false, in: db)
        }
        let vm = model(client)
        await vm.load()

        let targets = vm.targets(for: [library.solo])

        #expect(targets.map(\.name) == ["Paused", "Plain", "Smart"])
        #expect(targets.map(\.isSmart) == [false, false, true])
    }

    @Test
    func addToCollection() async throws {
        let client = try DatabaseClient(inMemory: ())
        let library = try await seed(client)
        let favourites = try await client.writer.write { db in
            let favourites = try Seed.collection("Favourites", in: db)
            try Seed.member(
                try #require(try SeriesRecord.fetchOne(db, key: library.tower.rawValue)),
                of: favourites, in: db)
            return try #require(favourites.id)
        }
        let vm = model(client)
        await vm.load()

        await vm.add([library.solo, library.omniscient, library.tower], to: favourites)

        let rows = try members(of: favourites, client)
        #expect(rows.map(\.seriesId) == [library.tower, library.solo, library.omniscient])
        #expect(rows.map(\.order) == [0, 1, 2])
        #expect(vm.collections.first?.count == 3)
        #expect(vm.actionFailure == nil)
    }

    @Test
    func removeFromCollection() async throws {
        let client = try DatabaseClient(inMemory: ())
        let library = try await seed(client)
        let (first, second) = try await client.writer.write { db in
            let first = try Seed.collection("First", in: db)
            let second = try Seed.collection("Second", in: db)
            let solo = try #require(try SeriesRecord.fetchOne(db, key: library.solo.rawValue))
            let tower = try #require(try SeriesRecord.fetchOne(db, key: library.tower.rawValue))
            try Seed.member(solo, of: first, in: db)
            try Seed.member(tower, of: first, in: db)
            try Seed.member(solo, of: second, in: db)
            return (try #require(first.id), try #require(second.id))
        }
        let vm = model(client)
        await vm.load()

        await vm.remove([library.solo, library.omniscient], from: first)

        #expect(try members(of: first, client).map(\.seriesId) == [library.tower])
        #expect(try members(of: second, client).map(\.seriesId) == [library.solo])
        #expect(vm.actionFailure == nil)
    }

    @Test
    func markUnread() async throws {
        let client = try DatabaseClient(inMemory: ())
        let library = try await seed(client)
        try await client.writer.write { db in
            let origin = try #require(
                try OriginRecord.filter(OriginRecord.Columns.seriesId == library.solo.rawValue)
                    .fetchOne(db))
            try Seed.chapter(2, origin: origin, progress: 1, in: db)
        }
        let vm = model(client)
        await vm.load()

        await vm.markUnread([library.solo])

        let progress = try await client.reader.read { db in
            try ChapterRecord.fetchAll(db).map(\.progress)
        }
        #expect(progress.allSatisfy { $0 == 0 })
        #expect(vm.entries.first { $0.id == library.solo }?.unreadCount == 2)
        #expect(vm.actionFailure == nil)
    }

    @Test
    func removeFromLibrary() async throws {
        let client = try DatabaseClient(inMemory: ())
        let library = try await seed(client)
        let favourites = try await client.writer.write { db in
            let favourites = try Seed.collection("Favourites", in: db)
            try Seed.member(
                try #require(try SeriesRecord.fetchOne(db, key: library.solo.rawValue)),
                of: favourites, in: db)
            return try #require(favourites.id)
        }
        let vm = model(client)
        await vm.load()
        vm.toggleSelecting()
        vm.select(library.solo, true)
        vm.select(library.tower, true)

        await vm.removeFromLibrary([library.solo])

        #expect(Set(vm.entries.map(\.id)) == [library.omniscient, library.tower])
        #expect(try members(of: favourites, client).isEmpty)
        #expect(vm.selection == [library.tower])
        #expect(vm.actionFailure == nil)
    }
}
