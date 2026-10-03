//
//  AuthenticatingSourceTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Testing
@testable import aletheia

@Suite("AuthenticatingSource")
struct AuthenticatingSourceTests {

    private struct Offline: NetworkConfiguration {
        func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
            throw NetworkError.offline
        }

        func get<Model: Decodable>(url: URL, headers: [String: String]?) async throws -> Model {
            throw NetworkError.offline
        }

        func get(url: URL, headers: [String: String]?) async throws -> Data {
            throw NetworkError.offline
        }

        func post<Request: Encodable, Response: Decodable>(
            url: URL, body: Request, headers: [String: String]?
        ) async throws -> Response {
            throw NetworkError.offline
        }
    }

    private struct NoCapture: AuthCapturing {
        @MainActor func capture(for spec: AuthSpecification) async throws -> SourceCredential {
            throw NetworkError.offline
        }
    }

    private struct Walled: AuthenticatingSource {
        let base = FakeSource()
        let specification = AuthSpecification(
            requirements: [], challengeURL: Seed.url, userAgent: nil, maneuver: "", interactive: false)
        let requester = AuthRequester(network: Offline(), capturer: NoCapture(), log: .shared)

        var descriptor: SourceDescriptor { base.descriptor }
        var capabilities: Set<SourceCapability> { [.authentication] }

        func search(_ query: SearchQuery) async throws -> SearchPage<SeriesStub> {
            try await base.search(query)
        }

        func details(seriesSlug: String) async throws -> SeriesDetail {
            try await base.details(seriesSlug: seriesSlug)
        }

        func chapters(seriesSlug: String) async throws -> [ChapterEntry] {
            try await base.chapters(seriesSlug: seriesSlug)
        }

        func content(seriesSlug: String, chapterSlug: String) async throws -> [PageURL] {
            try await base.content(seriesSlug: seriesSlug, chapterSlug: chapterSlug)
        }

        func pingURL() async -> URL {
            await base.pingURL()
        }
    }

    private func response(status: Int, headers: [String: String] = [:]) -> HTTPURLResponse {
        HTTPURLResponse(url: Seed.url, statusCode: status, httpVersion: nil, headerFields: headers)!
    }

    @Test(arguments: [
            (200, ["cf-mitigated": "Challenge"], ""),
            (403, ["Server": "cloudflare"], ""),
            (503, ["Server": "Cloudflare-NGINX"], ""),
            (200, [:], "<title>Just a moment...</title>"),
            (200, [:], "<script src=\"/cdn-cgi/challenge-platform/h/b\"></script>"),
        ])
    func challenge(status: Int, headers: [String: String], body: String) {
        let isChallenge = Walled().isCloudflareChallenge(
            response: response(status: status, headers: headers), body: Data(body.utf8))

        #expect(isChallenge)
    }

    @Test(arguments: [
            (200, ["Server": "cloudflare"], "<html>ok</html>"),
            (403, ["Server": "nginx"], "forbidden"),
            (404, [:], ""),
            (200, ["Server": "cloudflare"], "a.src='/cdn-cgi/challenge-platform/scripts/jsd/main.js'"),
        ])
    func notChallenge(status: Int, headers: [String: String], body: String) {
        let isChallenge = Walled().isCloudflareChallenge(
            response: response(status: status, headers: headers), body: Data(body.utf8))

        #expect(!isChallenge)
    }

    @Test(arguments: [
            (200, ["cf-mitigated": "Challenge"], "", "cf-mitigated"),
            (200, [:], "<title>Just a moment...</title>", "body:Just a moment"),
            (403, ["Server": "cloudflare"], "", "status:403"),
        ])
    func signal(status: Int, headers: [String: String], body: String, expected: String) {
        let signal = Walled().challengeSignal(
            response: response(status: status, headers: headers), body: Data(body.utf8))

        #expect(signal == expected)
    }

    @Test
    func noSignal() {
        let signal = Walled().challengeSignal(
            response: response(status: 200, headers: ["Server": "cloudflare"]),
            body: Data("<html>ok</html>".utf8))

        #expect(signal == nil)
    }
}
