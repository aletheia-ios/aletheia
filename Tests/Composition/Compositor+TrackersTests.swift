//
//  Compositor+TrackersTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import GRDB
import Testing

@testable import Aletheia

private enum Baka {
    static func series(_ id: Int64 = 7) -> String {
        #"""
        {"status":200,"data":{"id":\#(id),"state":"active","title":"Remote \#(id)","description":"About",
         "status":"releasing","type":"manga","total_chapters":"40"}}
        """#
    }

    static func listing(_ state: String = "reading", progress: Int = 2, rating: Int = 60)
        -> StubNetwork.Reply
    {
        StubNetwork.Reply(
            body: Data(
                #"{"status":200,"data":{"id":900,"state":"\#(state)","rating":\#(rating),"progress_chapter":\#(progress)}}"#
                    .utf8))
    }

    static let missing = StubNetwork.Reply(status: 404)

    static func keychain(
        _ credential: TrackerCredential = TrackerCredential(
            accessToken: "k", username: "reader", scoreFormat: .point100),
        for tracker: Tracker = .mangaBaka
    ) throws -> KeychainStore {
        let store = KeychainStore(service: "moe.aletheia.tests.\(UUID())")
        try store.save(credential, account: tracker.rawValue)
        return store
    }
}

@Suite("TrackerSyncer")
struct TrackerSyncerTests {

    private struct Unreachable: TrackerService {
        let tracker: Tracker = .anilist

        func viewer(token: String) async throws -> TrackerViewer { throw TrackerError.unavailable }

        func search(_ query: String, adult: Bool, token: String) async throws -> [TrackerCandidate]
        {
            throw TrackerError.unavailable
        }

        func entry(remoteId: Int64, token: String) async throws -> TrackerEntry {
            throw TrackerError.unavailable
        }

        func save(_ update: TrackerUpdate, token: String) async throws -> TrackerEntry {
            throw TrackerError.unavailable
        }

        func delete(_ entry: TrackerEntry, token: String) async throws {
            throw TrackerError.unavailable
        }
    }

    private func syncer(
        _ database: DatabaseClient, services: [Tracker: any TrackerService] = [:],
        network: RouteNetwork = RouteNetwork(),
        keychain: KeychainStore = KeychainStore(service: "moe.aletheia.tests.\(UUID())")
    ) -> TrackerSyncer {
        TrackerSyncer(
            database: database,
            authority: TrackerAuthority(
                network: network, services: services, keychain: keychain),
            services: services,
            log: .shared)
    }

    private func baka(
        _ database: DatabaseClient, _ network: RouteNetwork, _ keychain: KeychainStore
    )
        -> TrackerSyncer
    {
        syncer(
            database, services: [.mangaBaka: MangaBakaService(network: network)], network: network,
            keychain: keychain)
    }

    private func saved(_ client: DatabaseClient) async throws -> SeriesTrackerRecord {
        try #require(try await client.reader.read { try SeriesTrackerRecord.fetchOne($0) })
    }

    private func link(
        _ tracker: Tracker = .anilist, configure: (inout SeriesTrackerRecord) -> Void = { _ in },
        in db: Database
    ) throws -> SeriesTrackerRecord {
        let series = try Seed.series(in: db)
        var link = SeriesTrackerRecord(
            seriesId: series.id!, tracker: tracker, remoteId: 7, remoteTitle: "T")
        configure(&link)
        try link.insert(db)
        return link
    }

    private let entry = TrackerEntry(
        remoteId: 7, title: "T", synopsis: "A synopsis", publication: .Ongoing,
        titles: ["Main", "", "Alt"], covers: [URL(string: "https://cdn.test/c.jpg")!],
        tags: ["Drama", "Romance"], classification: .Suggestive)

    @Test
    func absorb() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let row = try link(in: db)

            let changed = try TrackerSyncer.absorb(
                entry, tracker: .anilist, series: row.seriesId, link: row.id, in: db)

            let metadata = try #require(try MetadataRecord.fetchOne(db))
            #expect(changed)
            #expect(metadata.supplier == "tracker:anilist")
            #expect(metadata.trackerId == row.id)
            #expect(metadata.synopsis == "A synopsis")
            #expect(metadata.classification == .Suggestive)
            #expect(metadata.publication == .Ongoing)

            #expect(Set(try TitleRecord.fetchAll(db).map(\.value)) == ["Main", "Alt"])
            #expect(try CoverRecord.fetchAll(db).map(\.url) == entry.covers)
            #expect(Set(try TagRecord.fetchAll(db).map(\.displayName)) == ["Drama", "Romance"])
            #expect(try SeriesTagRecord.fetchCount(db) == 2)
        }
    }

    @Test
    func absorbWithoutProse() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let row = try link(.myAnimeList, in: db)

            try TrackerSyncer.absorb(
                entry, tracker: .myAnimeList, series: row.seriesId, link: row.id, in: db)

            let metadata = try #require(try MetadataRecord.fetchOne(db))
            #expect(metadata.synopsis == "")
            #expect(metadata.classification == .Suggestive)
        }
    }

    @Test
    func absorbTwice() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let row = try link(in: db)

            for _ in 0..<2 {
                try TrackerSyncer.absorb(
                    entry, tracker: .anilist, series: row.seriesId, link: row.id, in: db)
            }

            #expect(try MetadataRecord.fetchCount(db) == 1)
            #expect(try TitleRecord.fetchCount(db) == 2)
            #expect(try CoverRecord.fetchCount(db) == 1)
            #expect(try SeriesTagRecord.fetchCount(db) == 2)
        }
    }

    @Test
    func missingService() async throws {
        let subject = syncer(try DatabaseClient(inMemory: ()))

        await #expect(throws: TrackerError.unavailable) {
            _ = try await subject.search(.anilist, query: "x", adult: false)
        }
    }

    @Test
    func notBulk() async throws {
        let subject = syncer(try DatabaseClient(inMemory: ()), services: [.anilist: Unreachable()])

        await #expect(throws: TrackerError.unavailable) {
            _ = try await subject.list(.anilist)
        }
    }

    @Test
    func pushWithoutService() async throws {
        let client = try DatabaseClient(inMemory: ())
        let row = try await client.writer.write { db in
            try link(configure: { $0.pendingProgress = 3 }, in: db)
        }

        await #expect(throws: TrackerError.unavailable) {
            try await syncer(client).push(row)
        }

        let stored = try await client.reader.read { try SeriesTrackerRecord.fetchOne($0) }
        #expect(stored?.pendingProgress == 3)
        #expect(stored?.syncError == nil)
    }

    @Test
    func emptyEdit() async throws {
        let client = try DatabaseClient(inMemory: ())
        let row = try await client.writer.write { db in
            try link(
                configure: {
                    $0.remoteProgress = 10
                    $0.remoteStatus = .reading
                    $0.pendingProgress = 8
                    $0.pendingStatus = .reading
                    $0.syncError = "old"
                }, in: db)
        }

        try await syncer(client, services: [.anilist: Unreachable()])
            .edit(row, update: TrackerUpdate(remoteId: 7))

        let stored = try #require(
            try await client.reader.read { try SeriesTrackerRecord.fetchOne($0) })
        #expect(stored.pendingProgress == nil)
        #expect(stored.pendingStatus == nil)
        #expect(stored.syncError == nil)
        #expect(stored.remoteProgress == 10)
        #expect(stored.syncedDate > .distantPast)
    }

    @Test
    func emptyEditKeepsHigherProgress() async throws {
        let client = try DatabaseClient(inMemory: ())
        let row = try await client.writer.write { db in
            try link(
                configure: {
                    $0.remoteProgress = 10
                    $0.pendingProgress = 12
                }, in: db)
        }

        try await syncer(client, services: [.anilist: Unreachable()])
            .edit(row, update: TrackerUpdate(remoteId: 7))

        let stored = try await client.reader.read { try SeriesTrackerRecord.fetchOne($0) }
        #expect(stored?.pendingProgress == 12)
    }

    @Test(.timeLimit(.minutes(1)))
    func unlinkLocal() async throws {
        let client = try DatabaseClient(inMemory: ())
        let row = try await client.writer.write { db in try link(in: db) }
        let service = RouteNetwork()

        try await syncer(client, services: [.anilist: AniListService(network: service)])
            .unlink(row, removeRemote: false)

        let counts = ValueObservation.tracking { try SeriesTrackerRecord.fetchCount($0) }
            .values(in: client.reader)
        for try await count in counts where count == 0 { break }
        #expect(service.requests.isEmpty)
    }

    @Test
    func linkListed() async throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try await client.writer.write { try Seed.series(in: $0) }
        let network = RouteNetwork()
        network.serve("GET", "/v1/series/7", json: Baka.series())
        network.serve("GET", "/v1/my/library/7", Baka.listing(progress: 5))
        let keychain = try Baka.keychain()
        defer { keychain.deleteAll() }

        try await baka(client, network, keychain).link(
            series: series.id!, tracker: .mangaBaka,
            candidate: TrackerCandidate(id: 7, title: "Candidate"), status: .reading)

        let row = try await saved(client)
        #expect(row.remoteTitle == "Remote 7")
        #expect(row.remoteStatus == .reading)
        #expect(row.remoteProgress == 5)
        #expect(row.remoteEntryId == 900)
        #expect(row.totalChapters == 40)
        #expect(row.syncedDate > .distantPast)
        #expect(network.requests.allSatisfy { $0.httpMethod == "GET" })

        let metadata = try await client.reader.read { try MetadataRecord.fetchOne($0) }
        #expect(metadata?.supplier == MetadataRecord.supplier(tracker: .mangaBaka))
        #expect(metadata?.synopsis == "About")
    }

    @Test
    func linkUnlisted() async throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try await client.writer.write { try Seed.series(in: $0) }
        let network = RouteNetwork()
        network.serve("GET", "/v1/series/7", json: Baka.series())
        network.serve("GET", "/v1/my/library/7", Baka.missing, Baka.listing(progress: 0))
        network.serve("PATCH", "/v1/my/library/7", Baka.missing)
        network.serve("POST", "/v1/my/library/7", StubNetwork.Reply(status: 201))
        let keychain = try Baka.keychain()
        defer { keychain.deleteAll() }

        try await baka(client, network, keychain).link(
            series: series.id!, tracker: .mangaBaka,
            candidate: TrackerCandidate(id: 7, title: "Candidate"), status: .reading)

        let body = try #require(network.requests("POST", "/v1/my/library/7").first).jsonBody
        #expect(body["state"] as? String == "reading")
        #expect(body["progress_chapter"] as? Int == 0)
        #expect(try await saved(client).remoteStatus == .reading)
    }

    @Test
    func push() async throws {
        let client = try DatabaseClient(inMemory: ())
        let row = try await client.writer.write { db in
            try link(
                .mangaBaka,
                configure: {
                    $0.remoteProgress = 2
                    $0.pendingProgress = 5
                    $0.syncError = "old"
                }, in: db)
        }
        let network = RouteNetwork()
        network.serve("GET", "/v1/series/7", json: Baka.series())
        network.serve(
            "GET", "/v1/my/library/7", Baka.listing(progress: 2), Baka.listing(progress: 5))
        network.serve("PATCH", "/v1/my/library/7", json: #"{"status":200,"data":true}"#)
        let keychain = try Baka.keychain()
        defer { keychain.deleteAll() }

        try await baka(client, network, keychain).push(row)

        let body = try #require(network.requests("PATCH", "/v1/my/library/7").first).jsonBody
        #expect(Set(body.keys) == ["progress_chapter"])
        #expect(body["progress_chapter"] as? Int == 5)

        let stored = try await saved(client)
        #expect(stored.pendingProgress == nil)
        #expect(stored.remoteProgress == 5)
        #expect(stored.syncError == nil)
        #expect(stored.syncedDate > .distantPast)
    }

    @Test
    func pushFails() async throws {
        let client = try DatabaseClient(inMemory: ())
        let row = try await client.writer.write { db in
            try link(
                .mangaBaka,
                configure: {
                    $0.remoteProgress = 2
                    $0.pendingProgress = 5
                }, in: db)
        }
        let network = RouteNetwork()
        network.serve("GET", "/v1/series/7", json: Baka.series())
        network.serve("GET", "/v1/my/library/7", Baka.listing(progress: 2))
        network.serve("PATCH", "/v1/my/library/7", status: 500, json: "{}")
        let keychain = try Baka.keychain()
        defer { keychain.deleteAll() }

        await #expect(throws: TrackerError.unavailable) {
            try await baka(client, network, keychain).push(row)
        }

        let stored = try await saved(client)
        #expect(stored.pendingProgress == 5)
        #expect(stored.syncError == TrackerError.unavailable.statusLine)
        #expect(stored.attemptedDate > .distantPast)
        #expect(stored.syncedDate == .distantPast)
    }

    @Test
    func pushDeadToken() async throws {
        let client = try DatabaseClient(inMemory: ())
        let row = try await client.writer.write { db in
            try link(.mangaBaka, configure: { $0.pendingProgress = 5 }, in: db)
        }
        let network = RouteNetwork()
        network.serve("GET", "/v1/series/7", json: Baka.series())
        network.serve("GET", "/v1/my/library/7", status: 401, json: "{}")
        let keychain = try Baka.keychain()
        defer { keychain.deleteAll() }

        await #expect(throws: TrackerError.reauthenticationRequired) {
            try await baka(client, network, keychain).push(row)
        }

        let stored = try await saved(client)
        #expect(stored.pendingProgress == 5)
        #expect(stored.syncError == nil)
    }

    @Test
    func editScore() async throws {
        let client = try DatabaseClient(inMemory: ())
        let row = try await client.writer.write { db in
            try link(.mangaBaka, configure: { $0.remoteProgress = 2 }, in: db)
        }
        let network = RouteNetwork()
        network.serve("GET", "/v1/series/7", json: Baka.series())
        network.serve("GET", "/v1/my/library/7", Baka.listing(progress: 2, rating: 80))
        network.serve("PATCH", "/v1/my/library/7", json: #"{"status":200,"data":true}"#)
        let keychain = try Baka.keychain()
        defer { keychain.deleteAll() }

        try await baka(client, network, keychain).edit(
            row, update: TrackerUpdate(remoteId: 7, score: 80))

        let body = try #require(network.requests("PATCH", "/v1/my/library/7").first).jsonBody
        #expect(Set(body.keys) == ["rating"])
        #expect(body["rating"] as? Int == 80)
        #expect(try await saved(client).remoteScore == 80)
    }

    @Test(.timeLimit(.minutes(1)))
    func unlinkRemote() async throws {
        let client = try DatabaseClient(inMemory: ())
        let row = try await client.writer.write { db in try link(.mangaBaka, in: db) }
        let network = RouteNetwork()
        network.serve("DELETE", "/v1/my/library/7", status: 204, json: "")
        let keychain = try Baka.keychain()
        defer { keychain.deleteAll() }

        try await baka(client, network, keychain).unlink(row, removeRemote: true)

        let counts = ValueObservation.tracking { try SeriesTrackerRecord.fetchCount($0) }
            .values(in: client.reader)
        for try await count in counts where count == 0 { break }
        let delete = try #require(network.requests("DELETE", "/v1/my/library/7").first)
        #expect(delete.value(forHTTPHeaderField: "x-api-key") == "k")
    }

    @Test
    func searchSignedOut() async throws {
        let network = RouteNetwork()
        let subject = syncer(
            try DatabaseClient(inMemory: ()),
            services: [.mangaBaka: MangaBakaService(network: network)], network: network)

        await #expect(throws: TrackerError.signedOut) {
            _ = try await subject.search(.mangaBaka, query: "x", adult: false)
        }
        #expect(network.requests.isEmpty)
    }

    @Test
    func search() async throws {
        let network = RouteNetwork()
        network.serve(
            "GET", "/v1/series/search",
            json: #"{"status":200,"data":[{"id":7,"state":"active","title":"Remote 7"}]}"#)
        let keychain = try Baka.keychain()
        defer { keychain.deleteAll() }

        let results = try await baka(try DatabaseClient(inMemory: ()), network, keychain)
            .search(.mangaBaka, query: "remote", adult: false)

        #expect(results.map(\.id) == [7])
    }

    @Test
    func remote() async throws {
        let network = RouteNetwork()
        network.serve("GET", "/v1/series/7", json: Baka.series())
        network.serve("GET", "/v1/my/library/7", Baka.listing(progress: 3))
        let keychain = try Baka.keychain()
        defer { keychain.deleteAll() }

        let entry = try await baka(try DatabaseClient(inMemory: ()), network, keychain)
            .remote(.mangaBaka, remoteId: 7)

        #expect(entry.progress == 3)
        #expect(
            network.requests("GET", "/v1/my/library/7").first?.value(
                forHTTPHeaderField: "x-api-key") == "k")
    }

    @Test
    func list() async throws {
        let network = RouteNetwork()
        network.serve(
            "GET", "/v2/my/library",
            json: #"""
                {"data":[{"entry":{"state":"reading","progress_chapter":3},
                          "series":{"id":7,"titles":[{"title":"Only","is_primary":true}]}}],
                 "pagination":{"count":1}}
                """#)
        let keychain = try Baka.keychain()
        defer { keychain.deleteAll() }

        let entries = try await baka(try DatabaseClient(inMemory: ()), network, keychain)
            .list(.mangaBaka)

        #expect(entries.map(\.remoteId) == [7])
        #expect(entries.first?.progress == 3)
    }

    @Test
    func recoverAndRetry() async throws {
        let network = RouteNetwork()
        network.serve(
            "GET", "/v2/manga/7", StubNetwork.Reply(status: 401),
            StubNetwork.Reply(
                body: Data(#"{"id":7,"title":"T","num_chapters":24,"nsfw":"white"}"#.utf8)))
        network.serve(
            "POST", "/v1/oauth2/token",
            json: #"{"access_token":"new","refresh_token":"r2","expires_in":3600}"#)
        let keychain = try Baka.keychain(
            TrackerCredential(
                accessToken: "old", refreshToken: "r", expiresDate: .now.addingTimeInterval(3600),
                username: "reader", scoreFormat: .point10),
            for: .myAnimeList)
        defer { keychain.deleteAll() }
        let subject = syncer(
            try DatabaseClient(inMemory: ()),
            services: [.myAnimeList: MyAnimeListService(network: network)], network: network,
            keychain: keychain)

        let entry = try await subject.remote(.myAnimeList, remoteId: 7)

        let reads = network.requests("GET", "/v2/manga/7")
        #expect(entry.title == "T")
        #expect(
            reads.map { $0.value(forHTTPHeaderField: "Authorization") } == [
                "Bearer old", "Bearer new",
            ])
        #expect(
            try keychain.load(TrackerCredential.self, account: "myanimelist")?.refreshToken == "r2")
    }

    @Test
    func refreshMetadata() async throws {
        let client = try DatabaseClient(inMemory: ())
        let row = try await client.writer.write { db in try link(.mangaBaka, in: db) }
        let network = RouteNetwork()
        network.serve("GET", "/v1/series/7", json: Baka.series())
        network.serve("GET", "/v1/my/library/7", Baka.listing())
        let keychain = try Baka.keychain()
        defer { keychain.deleteAll() }

        let outcome = await baka(client, network, keychain).refreshMetadata(row)

        let metadata = try await client.reader.read { try MetadataRecord.fetchOne($0) }
        #expect(outcome == .updated)
        #expect(metadata?.supplier == MetadataRecord.supplier(tracker: .mangaBaka))
        #expect(metadata?.trackerId == row.id)
        #expect(metadata?.synopsis == "About")
    }

    @Test
    func refreshMetadataRetitles() async throws {
        let client = try DatabaseClient(inMemory: ())
        let row = try await client.writer.write { db in try link(.mangaBaka, in: db) }
        let network = RouteNetwork()
        network.serve("GET", "/v1/series/7", json: Baka.series())
        network.serve("GET", "/v1/my/library/7", Baka.listing())
        let keychain = try Baka.keychain()
        defer { keychain.deleteAll() }
        let subject = baka(client, network, keychain)

        let first = await subject.refreshMetadata(row)
        let renamed = try await saved(client)
        let second = await subject.refreshMetadata(renamed)

        #expect(row.remoteTitle == "T")
        #expect(first == .updated)
        #expect(renamed.remoteTitle == "Remote 7")
        #expect(renamed.pendingProgress == nil)
        #expect([.updated, .unchanged].contains(second))
        #expect(try await saved(client).remoteTitle == "Remote 7")
    }

    @Test
    func refreshMetadataFails() async throws {
        let client = try DatabaseClient(inMemory: ())
        let row = try await client.writer.write { db in try link(.mangaBaka, in: db) }
        let network = RouteNetwork()
        network.serve("GET", "/v1/series/7", status: 500, json: "{}")
        network.serve("GET", "/v1/my/library/7", Baka.listing())
        let keychain = try Baka.keychain()
        defer { keychain.deleteAll() }

        let outcome = await baka(client, network, keychain).refreshMetadata(row)

        #expect(![.updated, .unchanged, .cancelled].contains(outcome))
        #expect(try await client.reader.read { try MetadataRecord.fetchCount($0) } == 0)
        #expect(try await saved(client).remoteTitle == "T")
    }
}

@Suite("Compositor.Trackers", .timeLimit(.minutes(1)))
@MainActor
struct CompositorTrackersTests {

    private func trackers(
        _ client: DatabaseClient, _ network: RouteNetwork, _ keychain: KeychainStore
    )
        -> Compositor.Trackers
    {
        let services: [Tracker: any TrackerService] = [
            .mangaBaka: MangaBakaService(network: network)
        ]
        let trackers = Compositor.Trackers(
            database: client,
            authority: TrackerAuthority(network: network, services: services, keychain: keychain),
            services: services)
        trackers.hydrate()
        return trackers
    }

    @Test
    func flush() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            let series = try Seed.series(in: db)
            let origin = try Seed.origin(series: series, source: nil, in: db)
            try Seed.chapter(5, origin: origin, progress: 1, in: db)
            var link = SeriesTrackerRecord(
                seriesId: series.id!, tracker: .mangaBaka, remoteId: 7, remoteTitle: "T",
                remoteStatus: .planning, remoteProgress: 2)
            try link.insert(db)
            try SeriesTrackerRecord.enqueue(for: series.id!, status: .reading, in: db)
        }
        let network = RouteNetwork()
        network.serve("GET", "/v1/series/7", json: Baka.series())
        network.serve(
            "GET", "/v1/my/library/7", Baka.listing("plan_to_read", progress: 2),
            Baka.listing("plan_to_read", progress: 5), Baka.listing("reading", progress: 5))
        network.serve("PATCH", "/v1/my/library/7", json: #"{"status":200,"data":true}"#)
        let keychain = try Baka.keychain()
        defer { keychain.deleteAll() }
        let subject = trackers(client, network, keychain)

        subject.flush()
        for lane in Array(subject.drains.values) { await lane.value }

        let bodies = network.requests("PATCH", "/v1/my/library/7").map(\.jsonBody)
        #expect(bodies.count == 2)
        #expect(bodies.first?["progress_chapter"] as? Int == 5)
        #expect(bodies.last?["state"] as? String == "reading")

        let row = try #require(
            try await client.reader.read { try SeriesTrackerRecord.fetchOne($0) })
        #expect(row.remoteProgress == 5)
        #expect(row.remoteStatus == .reading)
        #expect(row.pendingStatus == nil)
    }

    @Test
    func flushHalts() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            for remoteId: Int64 in [7, 8] {
                let series = try Seed.series(in: db)
                var link = SeriesTrackerRecord(
                    seriesId: series.id!, tracker: .mangaBaka, remoteId: remoteId, remoteTitle: "T")
                link.pendingProgress = 5
                try link.insert(db)
            }
        }
        let network = RouteNetwork()
        for path in ["/v1/series/7", "/v1/series/8"] {
            network.serve("GET", path, json: Baka.series())
        }
        for path in ["/v1/my/library/7", "/v1/my/library/8"] {
            network.serve("GET", path, status: 401, json: "{}")
        }
        let keychain = try Baka.keychain()
        defer { keychain.deleteAll() }
        let subject = trackers(client, network, keychain)

        subject.flush()
        await until { subject.needingSignIn.contains(.mangaBaka) }

        let rows = try await client.reader.read { try SeriesTrackerRecord.fetchAll($0) }
        let listings = network.requests.filter {
            $0.url?.path().hasPrefix("/v1/my/library") == true
        }
        #expect(subject.needingSignIn == [.mangaBaka])
        #expect(listings.count == 1)
        #expect(rows.allSatisfy { $0.pendingProgress == 5 && $0.syncError == nil })
    }
}
