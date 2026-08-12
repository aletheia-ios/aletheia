//
//  AniListServiceTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 12/8/2026.
//

import Testing
import Foundation
@testable import aletheia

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
        #expect(TrackerError.notFound.isRetryable == false)
        #expect(TrackerError.notFound.isTerminal == false)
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
}
