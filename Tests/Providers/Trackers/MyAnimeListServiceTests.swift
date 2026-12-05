//
//  MyAnimeListServiceTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Testing

@testable import Aletheia

@Suite("MyAnimeListService")
struct MyAnimeListServiceTests {
    private let network = RouteNetwork()
    private var subject: MyAnimeListService { MyAnimeListService(network: network) }

    private static let manga = """
        {"id":7,"title":"Umibe no Onnanoko","main_picture":{"large":"https://cdn.test/7.jpg"},
         "num_chapters":0,"status":"finished","start_date":"2019-05","nsfw":"gray","synopsis":"",
         "media_type":"one_shot",
         "authors":[{"node":{"first_name":"Inio","last_name":"Asano"},"role":"Story & Art"},
                    {"node":{"first_name":"Solo"},"role":"Art"},
                    {"node":{"first_name":"Third","last_name":"Person"},"role":"Art"}],
         "alternative_titles":{"synonyms":["Umibe","Umibe no Onnanoko"],"en":"A Girl on the Shore","ja":""},
         "genres":[{"name":"Drama"},{"name":"Romance"}],
         "my_list_status":{"status":"on_hold","score":7,"num_chapters_read":12}}
        """

    private func manga(nsfw: String = "white", genres: [String] = [], listed: Bool = false)
        -> String
    {
        let names = genres.map { #"{"name":"\#($0)"}"# }.joined(separator: ",")
        let status = listed ? #","my_list_status":{"status":"reading","score":0}"# : ""
        return
            #"{"id":7,"title":"T","num_chapters":24,"nsfw":"\#(nsfw)","genres":[\#(names)]\#(status)}"#
    }

    @Test
    func entryMapping() async throws {
        network.serve("GET", "/v2/manga/7", json: Self.manga)

        let entry = try await subject.entry(remoteId: 7, token: "t")

        #expect(entry.remoteId == 7)
        #expect(entry.title == "A Girl on the Shore")
        #expect(entry.totalChapters == nil)
        #expect(entry.year == 2019)
        #expect(entry.publication == .Completed)
        #expect(entry.classification == .Suggestive)
        #expect(entry.adult == false)
        #expect(entry.format == "One-shot")
        #expect(entry.synopsis == nil)
        #expect(entry.authors == "Inio Asano, Solo")
        #expect(entry.titles == ["Umibe no Onnanoko", "A Girl on the Shore", "Umibe"])
        #expect(entry.covers == [URL(string: "https://cdn.test/7.jpg")!])
        #expect(entry.tags == ["Drama", "Romance"])
        #expect(entry.entryId == 7)
        #expect(entry.status == .paused)
        #expect(entry.progress == 12)
        #expect(entry.score == 70)
    }

    @Test
    func blankEnglish() async throws {
        network.serve(
            "GET", "/v2/manga/197108",
            json: """
                {"id":197108,"title":"The Regressor and the Blind Saint",
                 "alternative_titles":{"synonyms":[],"en":"","ja":"회귀자와 맹인 성녀"}}
                """)

        let entry = try await subject.entry(remoteId: 197108, token: "t")

        #expect(entry.title == "The Regressor and the Blind Saint")
    }

    @Test
    func entryRequest() async throws {
        network.serve("GET", "/v2/manga/7", json: Self.manga)

        _ = try await subject.entry(remoteId: 7, token: "abc")

        let request = try #require(network.requests.first)
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer abc")
        #expect(request.value(forHTTPHeaderField: "User-Agent") == Constants.Trackers.userAgent)
        #expect(request.queryFields["fields"]?.first?.contains("my_list_status") == true)
    }

    @Test
    func eroticaGenre() async throws {
        network.serve("GET", "/v2/manga/7", json: manga(genres: ["Erotica"]))

        let entry = try await subject.entry(remoteId: 7, token: "t")

        #expect(entry.classification == .Explicit)
        #expect(entry.adult == false)
    }

    @Test
    func blackRating() async throws {
        network.serve("GET", "/v2/manga/7", json: manga(nsfw: "black"))

        let entry = try await subject.entry(remoteId: 7, token: "t")

        #expect(entry.classification == .Explicit)
        #expect(entry.adult)
    }

    @Test
    func ecchiGenre() async throws {
        network.serve("GET", "/v2/manga/7", json: manga(genres: ["Ecchi"]))

        let entry = try await subject.entry(remoteId: 7, token: "t")

        #expect(entry.classification == .Suggestive)
    }

    @Test
    func whiteRating() async throws {
        network.serve("GET", "/v2/manga/7", json: manga(genres: ["Drama"]))

        let entry = try await subject.entry(remoteId: 7, token: "t")

        #expect(entry.classification == .Unknown)
        #expect(entry.totalChapters == 24)
        #expect(entry.format == nil)
    }

    @Test
    func unlistedEntry() async throws {
        network.serve("GET", "/v2/manga/7", json: manga())

        let entry = try await subject.entry(remoteId: 7, token: "t")

        #expect(entry.isListed == false)
        #expect(entry.entryId == nil)
        #expect(entry.progress == 0)
    }

    @Test
    func unscoredEntry() async throws {
        network.serve("GET", "/v2/manga/7", json: manga(listed: true))

        let entry = try await subject.entry(remoteId: 7, token: "t")

        #expect(entry.isListed)
        #expect(entry.status == .reading)
        #expect(entry.score == nil)
    }

    @Test(arguments: [
        ("reading", Status.reading), ("plan_to_read", .planning), ("completed", .completed),
        ("dropped", .dropped), ("on_hold", .paused),
    ])
    func statusMapping(raw: String, status: Status) {
        #expect(Status(mal: raw) == status)
    }

    @Test
    func unknownStatus() {
        #expect(Status(mal: "rereading") == nil)
    }

    @Test
    func shortSearch() async throws {
        let results = try await subject.search("  ab  ", adult: false, token: "t")

        #expect(results.isEmpty)
        #expect(network.requests.isEmpty)
    }

    @Test
    func searchRequest() async throws {
        network.serve("GET", "/v2/manga", json: #"{"data":[]}"#)

        _ = try await subject.search(String(repeating: "a", count: 80), adult: false, token: "t")

        let request = try #require(network.requests.first)
        #expect(request.queryFields["q"] == [String(repeating: "a", count: 64)])
        #expect(request.queryFields["nsfw"] == ["false"])
        #expect(request.queryFields["limit"] == ["50"])
    }

    @Test
    func adultSearch() async throws {
        network.serve("GET", "/v2/manga", json: #"{"data":[]}"#)

        _ = try await subject.search("berserk", adult: true, token: "t")

        #expect(network.requests.first?.queryFields["nsfw"] == ["true"])
    }

    @Test
    func searchResults() async throws {
        network.serve("GET", "/v2/manga", json: #"{"data":[{"node":\#(Self.manga)}]}"#)

        let results = try await subject.search("umibe", adult: false, token: "t")

        let candidate = try #require(results.first)
        #expect(results.count == 1)
        #expect(candidate.id == 7)
        #expect(candidate.year == 2019)
        #expect(candidate.totalChapters == nil)
        #expect(candidate.status == .Completed)
        #expect(candidate.format == "One-shot")
        #expect(candidate.cover == URL(string: "https://cdn.test/7.jpg"))
    }

    @Test
    func viewer() async throws {
        network.serve(
            "GET", "/v2/users/@me", json: #"{"name":"reader","picture":"https://cdn.test/me.png"}"#)

        let viewer = try await subject.viewer(token: "t")

        #expect(viewer.name == "reader")
        #expect(viewer.avatar == URL(string: "https://cdn.test/me.png"))
        #expect(viewer.scoreFormat == .point10)
    }

    @Test
    func unauthorized() async throws {
        network.serve("GET", "/v2/manga/7", status: 401, json: "{}")

        await #expect(throws: TrackerError.reauthenticationRequired) {
            _ = try await subject.entry(remoteId: 7, token: "t")
        }
    }

    @Test
    func missingEntry() async throws {
        network.serve("GET", "/v2/manga/7", status: 404, json: "{}")

        await #expect(throws: TrackerError.notFound) {
            _ = try await subject.entry(remoteId: 7, token: "t")
        }
    }

    @Test(arguments: [403, 504])
    func throttled(status: Int) async throws {
        network.serve("GET", "/v2/manga/7", status: status, json: "{}")

        await #expect(throws: TrackerError.throttled(retryAfter: nil)) {
            _ = try await subject.entry(remoteId: 7, token: "t")
        }
    }

    @Test
    func pendingTitle() async throws {
        network.serve(
            "PATCH", "/v2/manga/7/my_list_status", status: 400,
            json: #"{"error":"invalid_content"}"#)

        await #expect(
            throws: TrackerError.rejected(
                "This series is still pending approval on MyAnimeList and cannot be added.")
        ) {
            _ = try await subject.save(TrackerUpdate(remoteId: 7, progress: 1), token: "t")
        }
    }

    @Test
    func refused() async throws {
        network.serve("PATCH", "/v2/manga/7/my_list_status", status: 400, json: #"{"error":"bad"}"#)

        await #expect(throws: TrackerError.rejected("MyAnimeList refused the change.")) {
            _ = try await subject.save(TrackerUpdate(remoteId: 7, progress: 1), token: "t")
        }
    }

    @Test
    func serverError() async throws {
        network.serve("GET", "/v2/manga/7", status: 500, json: "{}")

        await #expect(throws: TrackerError.unavailable) {
            _ = try await subject.entry(remoteId: 7, token: "t")
        }
    }

    @Test
    func htmlBody() async throws {
        network.serve("GET", "/v2/manga/7", json: "<html>banned</html>")

        await #expect(throws: TrackerError.unavailable) {
            _ = try await subject.entry(remoteId: 7, token: "t")
        }
    }

    @Test
    func offline() async throws {
        await #expect(throws: TrackerError.offline) {
            _ = try await subject.entry(remoteId: 7, token: "t")
        }
    }

    @Test
    func saveBody() async throws {
        network.serve(
            "PATCH", "/v2/manga/7/my_list_status",
            json: #"{"status":"completed","score":8,"num_chapters_read":40}"#)
        network.serve("GET", "/v2/manga/7", json: Self.manga)
        let start = try #require(
            Calendar.current.date(from: DateComponents(year: 2024, month: 3, day: 9, hour: 12)))

        let entry = try await subject.save(
            TrackerUpdate(
                remoteId: 7, progress: 40, status: .completed, score: 75, startDate: start),
            token: "t")

        let patch = try #require(network.requests("PATCH", "/v2/manga/7/my_list_status").first)
        #expect(
            patch.value(forHTTPHeaderField: "Content-Type") == "application/x-www-form-urlencoded")
        #expect(
            patch.formFields == [
                "num_chapters_read": "40", "status": "completed", "score": "8",
                "start_date": "2024-03-09",
            ])

        #expect(entry.status == .completed)
        #expect(entry.progress == 40)
        #expect(entry.score == 80)
        #expect(entry.title == "A Girl on the Shore")
    }

    @Test
    func sparseSave() async throws {
        network.serve("PATCH", "/v2/manga/7/my_list_status", json: #"{"status":"plan_to_read"}"#)
        network.serve("GET", "/v2/manga/7", json: Self.manga)

        let entry = try await subject.save(
            TrackerUpdate(remoteId: 7, status: .planning), token: "t")

        #expect(network.requests.first?.formFields == ["status": "plan_to_read"])
        #expect(entry.status == .planning)
        #expect(entry.progress == 12)
        #expect(entry.score == nil)
    }

    @Test
    func emptySave() async throws {
        network.serve("GET", "/v2/manga/7", json: Self.manga)

        let entry = try await subject.save(TrackerUpdate(remoteId: 7), token: "t")

        #expect(network.requests.map(\.httpMethod) == ["GET"])
        #expect(entry.progress == 12)
    }

    @Test
    func delete() async throws {
        network.serve("DELETE", "/v2/manga/7/my_list_status", json: "")

        try await subject.delete(TrackerEntry(remoteId: 7, title: "T"), token: "t")

        #expect(network.requests("DELETE", "/v2/manga/7/my_list_status").count == 1)
    }

    @Test
    func deleteMissing() async throws {
        network.serve("DELETE", "/v2/manga/7/my_list_status", status: 404, json: "")

        try await subject.delete(TrackerEntry(remoteId: 7, title: "T"), token: "t")
    }

    @Test
    func deleteFailure() async throws {
        network.serve("DELETE", "/v2/manga/7/my_list_status", status: 500, json: "")

        await #expect(throws: TrackerError.unavailable) {
            try await subject.delete(TrackerEntry(remoteId: 7, title: "T"), token: "t")
        }
    }

    @Test
    func listPaging() async throws {
        let next = "https://api.myanimelist.net/v2/users/@me/mangalist?offset=1000"
        network.serve(
            "GET", "/v2/users/@me/mangalist",
            StubNetwork.Reply(
                body: Data(
                    #"""
                    {"data":[{"node":{"id":1,"title":"A","num_chapters":0,"nsfw":"black"},
                              "list_status":{"status":"reading","num_chapters_read":4}}],
                     "paging":{"next":"\#(next)"}}
                    """#.utf8)),
            StubNetwork.Reply(
                body: Data(
                    #"{"data":[{"node":{"id":2,"title":"B","num_chapters":10}}],"paging":{}}"#.utf8)
            )
        )

        let entries = try await subject.list(token: "t")

        #expect(
            entries == [
                TrackerListEntry(
                    remoteId: 1, title: "A", totalChapters: nil, progress: 4, status: "reading",
                    adult: true),
                TrackerListEntry(remoteId: 2, title: "B", totalChapters: 10),
            ])

        #expect(network.requests.count == 2)
        #expect(network.requests.first?.queryFields["nsfw"] == ["true"])
        #expect(network.requests.last?.url?.absoluteString == next)
        #expect(network.requests.last?.value(forHTTPHeaderField: "Authorization") == "Bearer t")
    }
}
