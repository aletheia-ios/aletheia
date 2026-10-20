//
//  MangaBakaServiceTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Testing
@testable import aletheia

@Suite("MangaBakaService")
struct MangaBakaServiceTests {
    private let network = RouteNetwork()
    private var subject: MangaBakaService { MangaBakaService(network: network) }

    private static let series = """
        {"id":5,"state":"active","title":"Oyasumi Punpun","native_title":"Punpun",
         "romanized_title":"Oyasumi Punpun","titles":[{"title":"Goodnight Punpun"},{"title":null}],
         "cover":{"raw":{"url":"https://cdn.test/raw.png"},"x350":{"x3":"https://cdn.test/350.jpg"}},
         "authors":["Inio Asano"],"artists":["Inio Asano","Assistant"],"description":"",
         "published":{"start_date":"2007-03-15"},"status":"completed","content_rating":"suggestive",
         "type":"oel","total_chapters":"0",
         "tags_v2":[{"name":"Drama"},{"name":"Twist","is_spoiler":true},{"name":""}]}
        """

    private func series(
        id: Int64 = 5, state: String = "active", mergedWith: Int64? = nil,
        rating: String = "safe", chapters: String = "147"
    ) -> String {
        let merged = mergedWith.map { #","merged_with":\#($0)"# } ?? ""
        return #"""
            {"status":200,"data":{"id":\#(id),"state":"\#(state)"\#(merged),"title":"S\#(id)",
             "content_rating":"\#(rating)","total_chapters":"\#(chapters)","status":"releasing","type":"manga"}}
            """#
    }

    private func listing(state: String = "reading", rating: Double = 74.6, progress: Double = 12.7)
        -> String
    {
        #"{"status":200,"data":{"id":900,"state":"\#(state)","rating":\#(rating),"progress_chapter":\#(progress)}}"#
    }

    @Test
    func entryMapping() async throws {
        network.serve("GET", "/v1/series/5", json: #"{"status":200,"data":\#(Self.series)}"#)
        network.serve("GET", "/v1/my/library/5", json: listing(state: "rereading"))

        let entry = try await subject.entry(remoteId: 5, token: "k")

        #expect(entry.remoteId == 5)
        #expect(entry.title == "Oyasumi Punpun")
        #expect(entry.totalChapters == nil)
        #expect(entry.year == 2007)
        #expect(entry.publication == .Completed)
        #expect(entry.classification == .Suggestive)
        #expect(entry.adult == false)
        #expect(entry.format == "OEL")
        #expect(entry.synopsis == nil)
        #expect(entry.authors == "Inio Asano, Assistant")
        #expect(entry.titles == ["Oyasumi Punpun", "Punpun", "Goodnight Punpun"])
        #expect(entry.cover == URL(string: "https://cdn.test/350.jpg"))
        #expect(entry.covers == [URL(string: "https://cdn.test/raw.png")!])
        #expect(entry.tags == ["Drama"])
        #expect(entry.entryId == 900)
        #expect(entry.status == .reading)
        #expect(entry.progress == 12)
        #expect(entry.score == 75)
    }

    @Test
    func englishTitle() async throws {
        network.serve(
            "GET", "/v1/series/606406",
            json: #"""
                {"status":200,"data":{"id":606406,"state":"active","title":"Hoegwijawa Maengin Seongnyeo",
                 "native_title":"회귀자와 맹인 성녀","romanized_title":"Hoegwijawa Maengin Seongnyeo",
                 "titles":[{"language":"ko","title":"회귀자와 맹인 성녀","is_primary":true},
                           {"language":"ko-Latn","title":"Hoegwijawa Maengin Seongnyeo","is_primary":true},
                           {"language":"en","title":"Regressor and Blind Saint","is_primary":false},
                           {"language":"en","title":"The Regressor and the Blind Saint","is_primary":true},
                           {"language":"th","title":"ผู้ย้อนคืนกับนักบุญหญิงตาบอด","is_primary":true}],
                 "status":"releasing","type":"manhwa"}}
                """#)
        network.serve("GET", "/v1/my/library/606406", json: listing())

        let entry = try await subject.entry(remoteId: 606406, token: "k")

        #expect(entry.title == "The Regressor and the Blind Saint")
    }

    @Test
    func entryRequests() async throws {
        network.serve("GET", "/v1/series/5", json: series())
        network.serve("GET", "/v1/my/library/5", json: listing())

        _ = try await subject.entry(remoteId: 5, token: "k")

        let media = try #require(network.requests("GET", "/v1/series/5").first)
        let listed = try #require(network.requests("GET", "/v1/my/library/5").first)
        #expect(media.value(forHTTPHeaderField: "x-api-key") == nil)
        #expect(listed.value(forHTTPHeaderField: "x-api-key") == "k")
    }

    @Test(arguments: [
            ("safe", Classification.Safe, false), ("suggestive", .Suggestive, false),
            ("erotica", .Explicit, true), ("pornographic", .Explicit, true), ("other", .Unknown, false),
        ])
    func classification(rating: String, classification: Classification, adult: Bool) async throws {
        network.serve("GET", "/v1/series/5", json: series(rating: rating))
        network.serve("GET", "/v1/my/library/5", status: 404, json: "{}")

        let entry = try await subject.entry(remoteId: 5, token: "k")

        #expect(entry.classification == classification)
        #expect(entry.adult == adult)
    }

    @Test
    func unlisted() async throws {
        network.serve("GET", "/v1/series/5", json: series())
        network.serve("GET", "/v1/my/library/5", status: 404, json: #"{"status":404,"message":"x"}"#)

        let entry = try await subject.entry(remoteId: 5, token: "k")

        #expect(entry.isListed == false)
        #expect(entry.progress == 0)
        #expect(entry.score == nil)
        #expect(entry.totalChapters == 147)
        #expect(entry.publication == .Ongoing)
        #expect(entry.format == nil)
    }

    @Test
    func unscored() async throws {
        network.serve("GET", "/v1/series/5", json: series())
        network.serve("GET", "/v1/my/library/5", json: listing(rating: 0))

        let entry = try await subject.entry(remoteId: 5, token: "k")

        #expect(entry.score == nil)
    }

    @Test
    func deadListing() async throws {
        network.serve("GET", "/v1/series/5", json: series())
        network.serve("GET", "/v1/my/library/5", status: 401, json: "{}")

        await #expect(throws: TrackerError.reauthenticationRequired) {
            _ = try await subject.entry(remoteId: 5, token: "k")
        }
    }

    @Test
    func missingSeries() async throws {
        network.serve("GET", "/v1/series/5", status: 404, json: #"{"status":404,"message":"gone"}"#)
        network.serve("GET", "/v1/my/library/5", status: 404, json: "{}")

        await #expect(throws: TrackerError.notFound) {
            _ = try await subject.entry(remoteId: 5, token: "k")
        }
    }

    @Test
    func deletedSeries() async throws {
        network.serve("GET", "/v1/series/5", json: series(state: "deleted"))
        network.serve("GET", "/v1/my/library/5", status: 404, json: "{}")

        await #expect(throws: TrackerError.notFound) {
            _ = try await subject.entry(remoteId: 5, token: "k")
        }
    }

    @Test
    func mergedSeries() async throws {
        network.serve("GET", "/v1/series/5", json: series(state: "merged", mergedWith: 9))
        network.serve("GET", "/v1/my/library/5", status: 404, json: "{}")
        network.serve("GET", "/v1/series/9", json: series(id: 9))
        network.serve("GET", "/v1/my/library/9", json: listing())

        let entry = try await subject.entry(remoteId: 5, token: "k")

        #expect(entry.remoteId == 9)
        #expect(entry.isListed)
    }

    @Test
    func mergeChain() async throws {
        network.serve("GET", "/v1/series/5", json: series(state: "merged", mergedWith: 9))
        network.serve("GET", "/v1/my/library/5", status: 404, json: "{}")
        network.serve("GET", "/v1/series/9", json: series(id: 9, state: "merged", mergedWith: 11))
        network.serve("GET", "/v1/my/library/9", status: 404, json: "{}")

        await #expect(throws: TrackerError.notFound) {
            _ = try await subject.entry(remoteId: 5, token: "k")
        }
        #expect(network.requests("GET", "/v1/series/11").isEmpty)
    }

    @Test(arguments: [
            ("reading", Status.reading), ("rereading", .reading), ("plan_to_read", .planning),
            ("considering", .planning), ("completed", .completed), ("dropped", .dropped),
            ("paused", .paused),
        ])
    func statusMapping(raw: String, status: Status) {
        #expect(Status(mangaBaka: raw) == status)
    }

    @Test
    func unknownStatus() {
        #expect(Status(mangaBaka: "on_hold") == nil)
    }

    @Test
    func blankSearch() async throws {
        let results = try await subject.search("   ", adult: false, token: "k")

        #expect(results.isEmpty)
        #expect(network.requests.isEmpty)
    }

    @Test
    func searchRequest() async throws {
        network.serve("GET", "/v1/series/search", json: #"{"status":200,"data":[]}"#)

        _ = try await subject.search(" punpun ", adult: false, token: "k")

        let request = try #require(network.requests.first)
        #expect(request.queryFields["q"] == ["punpun"])
        #expect(request.queryFields["not_content_rating"] == ["erotica", "pornographic"])
        #expect(request.value(forHTTPHeaderField: "x-api-key") == nil)
    }

    @Test
    func adultSearch() async throws {
        network.serve("GET", "/v1/series/search", json: #"{"status":200,"data":[]}"#)

        _ = try await subject.search("punpun", adult: true, token: "k")

        #expect(network.requests.first?.queryFields["not_content_rating"] == nil)
    }

    @Test
    func searchResults() async throws {
        network.serve(
            "GET", "/v1/series/search",
            json: #"""
                {"status":200,"data":[\#(Self.series),
                 {"id":6,"state":"merged","merged_with":5,"title":"Old"},
                 {"id":7,"title":"No State"}]}
                """#)

        let results = try await subject.search("punpun", adult: false, token: "k")

        #expect(results.map(\.id) == [5, 7])
        #expect(results.first?.cover == URL(string: "https://cdn.test/350.jpg"))
        #expect(results.first?.year == 2007)
    }

    @Test
    func viewer() async throws {
        network.serve(
            "GET", "/v1/my/profile",
            json: #"{"status":200,"data":{"nickname":"","preferred_username":"reader","rating_steps":20}}"#)

        let viewer = try await subject.viewer(token: "k")

        #expect(viewer.name == "reader")
        #expect(viewer.avatar == nil)
        #expect(viewer.scoreFormat == .point5)
        #expect(network.requests.first?.value(forHTTPHeaderField: "x-api-key") == "k")
    }

    @Test(arguments: [
            ("5", ScoreFormat.point10Decimal), ("10", .point10), ("20", .point5), ("25", .point100),
            ("null", .point100),
        ])
    func viewerFormat(steps: String, format: ScoreFormat) async throws {
        network.serve(
            "GET", "/v1/my/profile", json: #"{"status":200,"data":{"rating_steps":\#(steps)}}"#)

        let viewer = try await subject.viewer(token: "k")

        #expect(viewer.scoreFormat == format)
        #expect(viewer.name == "Signed in")
    }

    @Test
    func saveBody() async throws {
        network.serve("PATCH", "/v1/my/library/5", json: #"{"status":200,"data":true}"#)
        network.serve("GET", "/v1/series/5", json: series())
        network.serve("GET", "/v1/my/library/5", json: listing())
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = try #require(calendar.date(from: DateComponents(year: 2024, month: 3, day: 9)))

        let entry = try await subject.save(
            TrackerUpdate(remoteId: 5, progress: 20_000, status: .paused, score: 150, startDate: start),
            token: "k")

        let patch = try #require(network.requests("PATCH", "/v1/my/library/5").first)
        let body = patch.jsonBody
        #expect(patch.value(forHTTPHeaderField: "Content-Type") == "application/json")
        #expect(body["progress_chapter"] as? Int == 10_000)
        #expect(body["state"] as? String == "paused")
        #expect(body["rating"] as? Int == 100)
        #expect(body["start_date"] as? String == "2024-03-09")

        #expect(entry.progress == 12)
        #expect(entry.status == .reading)
    }

    @Test
    func sparseSave() async throws {
        network.serve("PATCH", "/v1/my/library/5", json: #"{"status":200,"data":true}"#)
        network.serve("GET", "/v1/series/5", json: series())
        network.serve("GET", "/v1/my/library/5", json: listing())

        _ = try await subject.save(TrackerUpdate(remoteId: 5, progress: -3), token: "k")

        let body = try #require(network.requests("PATCH", "/v1/my/library/5").first).jsonBody
        #expect(Set(body.keys) == ["progress_chapter"])
        #expect(body["progress_chapter"] as? Int == 0)
    }

    @Test
    func saveCreates() async throws {
        network.serve("PATCH", "/v1/my/library/5", status: 404, json: "{}")
        network.serve("POST", "/v1/my/library/5", status: 201, json: "{}")
        network.serve("GET", "/v1/series/5", json: series())
        network.serve("GET", "/v1/my/library/5", json: listing())

        _ = try await subject.save(TrackerUpdate(remoteId: 5, status: .reading), token: "k")

        #expect(network.requests("PATCH", "/v1/my/library/5").count == 1)
        #expect(network.requests("POST", "/v1/my/library/5").count == 1)
    }

    @Test
    func saveRepatches() async throws {
        network.serve(
            "PATCH", "/v1/my/library/5",
            StubNetwork.Reply(status: 404), StubNetwork.Reply(status: 200))
        network.serve("POST", "/v1/my/library/5", status: 409, json: "{}")
        network.serve("GET", "/v1/series/5", json: series())
        network.serve("GET", "/v1/my/library/5", json: listing())

        _ = try await subject.save(TrackerUpdate(remoteId: 5, status: .reading), token: "k")

        #expect(network.requests("PATCH", "/v1/my/library/5").count == 2)
    }

    @Test
    func saveGivesUp() async throws {
        network.serve("PATCH", "/v1/my/library/5", status: 404, json: "{}")
        network.serve("POST", "/v1/my/library/5", status: 409, json: "{}")

        await #expect(throws: TrackerError.rejected("MangaBaka would not record the change.")) {
            _ = try await subject.save(TrackerUpdate(remoteId: 5, status: .reading), token: "k")
        }
    }

    @Test
    func emptySave() async throws {
        network.serve("GET", "/v1/series/5", json: series())
        network.serve("GET", "/v1/my/library/5", json: listing())

        _ = try await subject.save(TrackerUpdate(remoteId: 5), token: "k")

        #expect(network.requests.allSatisfy { $0.httpMethod == "GET" })
    }

    @Test
    func forbiddenMessage() async throws {
        network.serve(
            "PATCH", "/v1/my/library/5", status: 403,
            json: #"{"status":403,"message":"Token lacks library.write"}"#)

        await #expect(throws: TrackerError.rejected("Token lacks library.write")) {
            _ = try await subject.save(TrackerUpdate(remoteId: 5, progress: 1), token: "k")
        }
    }

    @Test(arguments: [
            (401, TrackerError.reauthenticationRequired),
            (403, .rejected("This token is not allowed to do that.")),
            (400, .rejected("MangaBaka refused the change.")),
            (429, .throttled(retryAfter: nil)),
            (500, .unavailable),
        ])
    func failures(status: Int, error: TrackerError) async throws {
        network.serve("PATCH", "/v1/my/library/5", status: status, json: "{}")

        await #expect(throws: error) {
            _ = try await subject.save(TrackerUpdate(remoteId: 5, progress: 1), token: "k")
        }
    }

    @Test
    func offline() async throws {
        await #expect(throws: TrackerError.offline) {
            _ = try await subject.search("punpun", adult: false, token: "k")
        }
    }

    @Test
    func deleteMissing() async throws {
        network.serve("DELETE", "/v1/my/library/5", status: 404, json: "{}")

        try await subject.delete(TrackerEntry(remoteId: 5, title: "S"), token: "k")

        #expect(network.requests.first?.value(forHTTPHeaderField: "x-api-key") == "k")
    }

    @Test
    func deleteUnauthorized() async throws {
        network.serve("DELETE", "/v1/my/library/5", status: 401, json: "{}")

        await #expect(throws: TrackerError.reauthenticationRequired) {
            try await subject.delete(TrackerEntry(remoteId: 5, title: "S"), token: "k")
        }
    }

    @Test
    func listPaging() async throws {
        network.serve(
            "GET", "/v2/my/library",
            StubNetwork.Reply(
                body: Data(
                    #"""
                    {"data":[
                      {"entry":{"state":"reading","progress_chapter":4.5},
                       "series":{"id":1,"total_chapters":30,"content_rating":"erotica",
                                 "titles":[{"language":"ja","title":"Native","is_primary":true},
                                           {"language":"en","title":"English"}],
                                 "cover":{"raw":"https://cdn.test/r.png"}}},
                      {"entry":{"state":"reading"}}],
                     "pagination":{"count":2}}
                    """#.utf8)),
            StubNetwork.Reply(
                body: Data(
                    #"""
                    {"data":[{"series":{"id":2,"titles":[{"title":"Only","is_primary":true}],
                               "cover":{"raw":"https://cdn.test/r2.png",
                                        "x350":"https://cdn.test/x350@1/aGk"}}}],
                     "pagination":{"count":2}}
                    """#.utf8))
        )

        let entries = try await subject.list(token: "k")

        #expect(
            entries == [
                TrackerListEntry(
                    remoteId: 1, title: "English", cover: URL(string: "https://cdn.test/r.png"),
                    totalChapters: 30, progress: 4, status: "reading", adult: true),
                TrackerListEntry(
                    remoteId: 2, title: "Only", cover: URL(string: "https://cdn.test/x350@3/aGk")),
            ])

        #expect(network.requests.map { $0.queryFields["page"] } == [["1"], ["2"]])
        #expect(network.requests.allSatisfy { $0.queryFields["limit"] == ["100"] })
    }

    @Test
    func listEmpty() async throws {
        network.serve("GET", "/v2/my/library", json: #"{"data":[],"pagination":{"count":50}}"#)

        let entries = try await subject.list(token: "k")

        #expect(entries.isEmpty)
        #expect(network.requests.count == 1)
    }
}
