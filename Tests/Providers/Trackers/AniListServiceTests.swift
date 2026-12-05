//
//  AniListServiceTests.swift
//  Tests
//
//  Created by Angelo Carasig on 12/8/2026.
//

import Foundation
import Testing

@testable import Aletheia

@Suite("AniListService")
struct AniListServiceTests {

    private struct Stub: NetworkConfiguration {
        let status: Int
        let body: String

        func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: status,
                httpVersion: nil,
                headerFields: nil
            )!
            return (Data(body.utf8), response)
        }

        func get<Model: Decodable>(url: URL, headers: [String: String]?) async throws -> Model {
            throw NetworkError.offline
        }

        func get(url: URL, headers: [String: String]?) async throws -> Data {
            throw NetworkError.offline
        }

        func post<Request: Encodable, Response: Decodable>(
            url: URL,
            body: Request,
            headers: [String: String]?
        ) async throws -> Response {
            throw NetworkError.offline
        }
    }

    private func service(status: Int, body: String) -> AniListService {
        AniListService(network: Stub(status: status, body: body))
    }

    @Test
    func missingEntry() async throws {
        let subject = service(
            status: 404,
            body: #"{"errors":[{"message":"Not Found.","status":404}],"data":{"Media":null}}"#
        )

        await #expect(throws: TrackerError.notFound) {
            _ = try await subject.entry(remoteId: 999_999_999, token: "t")
        }
    }

    @Test
    func missingEntryIsNotRetryable() {
        let error = TrackerError.notFound

        #expect(error.isRetryable == false)

        #expect(error.isTerminal == false)
    }

    @Test
    func emptySearch() async throws {
        let subject = service(status: 200, body: #"{"data":{"Page":{"media":[]}}}"#)

        let results = try await subject.search("zzqqxx nonexistent", adult: false, token: "t")

        #expect(results.isEmpty)
    }

    @Test
    func populatedSearch() async throws {
        let subject = service(
            status: 200,
            body: #"{"data":{"Page":{"media":[{"id":30013,"title":{"romaji":"One Piece"}}]}}}"#
        )

        let results = try await subject.search("one piece", adult: false, token: "t")

        #expect(results.count == 1)
        #expect(results.first?.id == 30013)
    }

    @Test
    func deadToken() async throws {
        let subject = service(
            status: 400,
            body: #"{"errors":[{"message":"Invalid token","status":400}]}"#
        )

        await #expect(throws: TrackerError.reauthenticationRequired) {
            _ = try await subject.search("anything", adult: false, token: "dead")
        }
    }

    @Test
    func errorWithoutData() async throws {
        let subject = service(
            status: 400,
            body: #"{"errors":[{"message":"validation error","status":400}],"data":null}"#
        )

        await #expect(throws: TrackerError.rejected("validation error")) {
            _ = try await subject.search("anything", adult: false, token: "t")
        }
    }

    private static let endpoint = Constants.Trackers.anilistAPI.path()

    private static let media = """
        {"data":{"Media":{"id":30013,"title":{"romaji":"One Piece","english":null,"native":"One Piece"},
         "chapters":null,"coverImage":{"extraLarge":"https://cdn.test/op.jpg"},"status":"RELEASING",
         "isAdult":false,"genres":["Action","Ecchi"],"synonyms":["OP"],"format":"ONE_SHOT",
         "startDate":{"year":1997},"description":"",
         "tags":[{"name":"Pirates","rank":90},{"name":"Low","rank":59},
                 {"name":"Twist","rank":95,"isMediaSpoiler":true},{"name":"Reveal","rank":95,"isGeneralSpoiler":true}],
         "staff":{"edges":[{"role":"Story","node":{"name":{"full":"Eiichiro Oda"}}},{"role":"Art","node":{"name":null}}]},
         "mediaListEntry":{"id":444,"status":"REPEATING","progress":1100,"scoreRaw":0}}}}
        """

    private func routed(_ replies: StubNetwork.Reply...) -> (AniListService, RouteNetwork) {
        let network = RouteNetwork()
        network.serve("POST", Self.endpoint, replies: replies)
        return (AniListService(network: network), network)
    }

    private func reply(_ json: String, status: Int = 200) -> StubNetwork.Reply {
        StubNetwork.Reply(status: status, body: Data(json.utf8))
    }

    @Test
    func entryMapping() async throws {
        let subject = service(status: 200, body: Self.media)

        let entry = try await subject.entry(remoteId: 30013, token: "t")

        #expect(entry.remoteId == 30013)
        #expect(entry.title == "One Piece")
        #expect(entry.totalChapters == nil)
        #expect(entry.year == 1997)
        #expect(entry.publication == .Ongoing)
        #expect(entry.classification == .Suggestive)
        #expect(entry.adult == false)
        #expect(entry.format == "One-shot")
        #expect(entry.synopsis == nil)
        #expect(entry.authors == "Eiichiro Oda")
        #expect(entry.titles == ["One Piece", "OP"])
        #expect(entry.covers == [URL(string: "https://cdn.test/op.jpg")!])
        #expect(entry.tags == ["Pirates"])
        #expect(entry.entryId == 444)
        #expect(entry.status == .reading)
        #expect(entry.progress == 1100)
        #expect(entry.score == nil)
    }

    @Test
    func englishSynonym() async throws {
        let subject = service(
            status: 200,
            body: """
                {"data":{"Media":{"id":217902,
                 "title":{"romaji":"Hoegwijawa Maengin Seongnyeo","english":null,"native":"회귀자와 맹인 성녀"},
                 "synonyms":["The Regressor and the Blind Saintess","The Regressionist and the Blind Saintess"],
                 "status":"RELEASING"}}}
                """)

        let entry = try await subject.entry(remoteId: 217902, token: "t")

        #expect(entry.title == "The Regressor and the Blind Saintess")
    }

    @Test
    func romajiFallback() async throws {
        let subject = service(
            status: 200,
            body: """
                {"data":{"Media":{"id":1,"title":{"romaji":"Kimetsu no Yaiba","english":null,"native":"鬼滅の刃"},
                 "synonyms":["Kimetsu"],"status":"FINISHED"}}}
                """)

        let entry = try await subject.entry(remoteId: 1, token: "t")

        #expect(entry.title == "Kimetsu no Yaiba")
    }

    @Test
    func adultEntry() async throws {
        let subject = service(
            status: 200,
            body:
                #"{"data":{"Media":{"id":1,"title":{"romaji":"R"},"isAdult":true,"genres":["Drama"]}}}"#
        )

        let entry = try await subject.entry(remoteId: 1, token: "t")

        #expect(entry.classification == .Explicit)
        #expect(entry.adult)
        #expect(entry.isListed == false)
    }

    @Test
    func plainEntry() async throws {
        let subject = service(
            status: 200,
            body:
                #"{"data":{"Media":{"id":1,"title":{"native":"N"},"format":"MANGA","status":"HIATUS"}}}"#
        )

        let entry = try await subject.entry(remoteId: 1, token: "t")

        #expect(entry.classification == .Unknown)
        #expect(entry.title == "N")
        #expect(entry.format == nil)
        #expect(entry.publication == .Hiatus)
    }

    @Test
    func entryRequest() async throws {
        let (subject, network) = routed(reply(Self.media))

        _ = try await subject.entry(remoteId: 30013, token: "abc")

        let request = try #require(network.requests.first)
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer abc")
        #expect((request.jsonBody["variables"] as? [String: Any])?["id"] as? Int == 30013)
    }

    @Test
    func mediaStatusVersion() async throws {
        let (entryService, entryNetwork) = routed(reply(Self.media))
        let (searchService, searchNetwork) = routed(reply(#"{"data":{"Page":{"media":[]}}}"#))

        _ = try await entryService.entry(remoteId: 30013, token: "t")
        _ = try await searchService.search("hxh", adult: false, token: "t")

        for network in [entryNetwork, searchNetwork] {
            let document = try #require(network.requests.first?.jsonBody["query"] as? String)
            #expect(document.contains("status(version: 2)"))
        }
    }

    @Test(arguments: [
        ("CURRENT", Status.reading), ("REPEATING", .reading), ("PLANNING", .planning),
        ("COMPLETED", .completed), ("DROPPED", .dropped), ("PAUSED", .paused),
    ])
    func statusMapping(raw: String, status: Status) {
        #expect(Status(anilist: raw) == status)
    }

    @Test
    func unknownStatus() {
        #expect(Status(anilist: "reading") == nil)
    }

    @Test
    func throttled() async throws {
        let (subject, _) = routed(
            StubNetwork.Reply(status: 429, body: Data(), headers: ["Retry-After": "30"]))

        await #expect(throws: TrackerError.throttled(retryAfter: 30)) {
            _ = try await subject.search("x", adult: false, token: "t")
        }
    }

    @Test
    func offline() async throws {
        let subject = AniListService(network: RouteNetwork())

        await #expect(throws: TrackerError.offline) {
            _ = try await subject.search("x", adult: false, token: "t")
        }
    }

    @Test
    func emptyBody() async throws {
        let subject = service(status: 200, body: "{}")

        await #expect(throws: TrackerError.unavailable) {
            _ = try await subject.search("x", adult: false, token: "t")
        }
    }

    @Test
    func adultSearch() async throws {
        let (subject, network) = routed(reply(#"{"data":{"Page":{"media":[]}}}"#))

        _ = try await subject.search("x", adult: true, token: "t")

        let variables = try #require(
            network.requests.first?.jsonBody["variables"] as? [String: Any])
        #expect(variables["adult"] == nil)
        #expect(variables["q"] as? String == "x")
    }

    @Test
    func safeSearch() async throws {
        let (subject, network) = routed(reply(#"{"data":{"Page":{"media":[]}}}"#))

        _ = try await subject.search("x", adult: false, token: "t")

        let variables = try #require(
            network.requests.first?.jsonBody["variables"] as? [String: Any])
        #expect(variables["adult"] as? Bool == false)
    }

    @Test
    func viewer() async throws {
        let subject = service(
            status: 200,
            body: #"""
                {"data":{"Viewer":{"id":1,"name":"reader","avatar":{"large":"https://cdn.test/a.png"},
                 "mediaListOptions":{"scoreFormat":"POINT_3"}}}}
                """#)

        let viewer = try await subject.viewer(token: "t")

        #expect(
            viewer
                == TrackerViewer(
                    name: "reader", avatar: URL(string: "https://cdn.test/a.png"),
                    scoreFormat: .point3))
    }

    @Test
    func viewerFallback() async throws {
        let subject = service(status: 200, body: #"{"data":{"Viewer":{"id":1,"name":"reader"}}}"#)

        let viewer = try await subject.viewer(token: "t")

        #expect(viewer.scoreFormat == .point10)
    }

    @Test
    func saveBody() async throws {
        let (subject, network) = routed(
            reply(
                #"""
                {"data":{"SaveMediaListEntry":{"id":444,"status":"PAUSED","progress":12,"scoreRaw":75,
                 "media":{"id":30013,"title":{"english":"One Piece"},"chapters":1100}}}}
                """#))
        let start = try #require(
            Calendar.current.date(from: DateComponents(year: 2024, month: 3, day: 9, hour: 23)))

        let entry = try await subject.save(
            TrackerUpdate(
                remoteId: 30013, progress: 12, status: .paused, score: 75, startDate: start),
            token: "t")

        let body = try #require(network.requests.first).jsonBody
        let query = try #require(body["query"] as? String)
        let variables = try #require(body["variables"] as? [String: Any])
        #expect(query.contains("progress: $progress"))
        #expect(query.contains("$startedAt: FuzzyDateInput"))
        #expect(query.contains("customLists") == false)
        #expect(variables["mediaId"] as? Int == 30013)
        #expect(variables["progress"] as? Int == 12)
        #expect(variables["status"] as? String == "PAUSED")
        #expect(variables["scoreRaw"] as? Int == 75)
        #expect(variables["startedAt"] as? [String: Int] == ["year": 2024, "month": 3, "day": 9])

        #expect(
            entry
                == TrackerEntry(
                    remoteId: 30013, title: "One Piece", totalChapters: 1100, entryId: 444,
                    status: .paused, progress: 12, score: 75))
    }

    @Test
    func sparseSave() async throws {
        let (subject, network) = routed(
            reply(
                #"{"data":{"SaveMediaListEntry":{"id":444,"status":"COMPLETED","progress":0,"scoreRaw":0}}}"#
            ))

        let entry = try await subject.save(
            TrackerUpdate(remoteId: 30013, status: .completed), token: "t")

        let body = try #require(network.requests.first).jsonBody
        let variables = try #require(body["variables"] as? [String: Any])
        #expect(Set(variables.keys) == ["mediaId", "status"])
        #expect((body["query"] as? String)?.contains("$progress") == false)
        #expect(entry.score == nil)
        #expect(entry.status == .completed)
    }

    @Test
    func deleteUnlisted() async throws {
        let (subject, network) = routed()

        try await subject.delete(TrackerEntry(remoteId: 30013, title: "One Piece"), token: "t")

        #expect(network.requests.isEmpty)
    }

    @Test
    func deleteListed() async throws {
        let (subject, network) = routed(
            reply(#"{"data":{"DeleteMediaListEntry":{"deleted":true}}}"#))

        try await subject.delete(
            TrackerEntry(remoteId: 30013, title: "One Piece", entryId: 444), token: "t")

        let variables = try #require(
            network.requests.first?.jsonBody["variables"] as? [String: Any])
        #expect(variables["id"] as? Int == 444)
    }

    @Test
    func listDedupes() async throws {
        let (subject, network) = routed(
            reply(#"{"data":{"Viewer":{"id":1,"name":"reader"}}}"#),
            reply(
                #"""
                {"data":{"MediaListCollection":{"lists":[
                  {"entries":[{"id":1,"status":"CURRENT","progress":5,
                               "media":{"id":10,"title":{"romaji":"A"},"chapters":20,"isAdult":true}},
                              {"id":2,"status":"PLANNING","media":null}]},
                  {"entries":[{"id":1,"status":"CURRENT","progress":5,
                               "media":{"id":10,"title":{"romaji":"A"}}},
                              {"id":3,"status":"PAUSED","media":{"id":10,"title":{"romaji":"A"}}}]},
                  {"entries":null}]}}}
                """#)
        )

        let entries = try await subject.list(token: "t")

        #expect(
            entries == [
                TrackerListEntry(
                    remoteId: 10, title: "A", totalChapters: 20, progress: 5, status: "CURRENT",
                    adult: true),
                TrackerListEntry(remoteId: 10, title: "A", status: "PAUSED"),
            ])

        let variables = try #require(network.requests.last?.jsonBody["variables"] as? [String: Any])
        #expect(variables["userName"] as? String == "reader")
    }
}
