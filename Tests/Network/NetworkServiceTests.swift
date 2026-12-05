//
//  NetworkServiceTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Testing

@testable import Aletheia

@Suite("NetworkService")
struct NetworkServiceTests {

    private struct Stamped: Decodable {
        let date: Date
    }

    private func data(_ json: String) -> URL {
        URL(string: "data:application/json;base64,\(Data(json.utf8).base64EncodedString())")!
    }

    @Test(arguments: [
        "2026-01-05T00:00:00Z", "2026-01-05T00:00:00+00:00", "2026-01-05T00:00:00.000Z",
    ])
    func decodesDates(value: String) async throws {
        let service = NetworkService()

        let stamped: Stamped = try await service.get(url: data("{\"date\":\"\(value)\"}"))

        #expect(stamped.date == Date(timeIntervalSince1970: 1_767_571_200))
    }

    @Test
    func rejectsUnknownDate() async throws {
        let service = NetworkService()

        let error = await #expect(throws: NetworkError.self) {
            let _: Stamped = try await service.get(url: data("{\"date\":\"5 January 2026\"}"))
        }

        guard case .decoding(let type, _) = error else {
            Issue.record("expected a decoding error, got \(String(describing: error))")
            return
        }
        #expect(type == "Stamped")
    }

    @Test
    func rawData() async throws {
        let service = NetworkService()

        let body = try await service.get(url: data("[1,2,3]"))

        #expect(body == Data("[1,2,3]".utf8))
    }

    @Test
    func sendNeedsHTTP() async throws {
        let service = NetworkService()

        let error = await #expect(throws: NetworkError.self) {
            _ = try await service.send(URLRequest(url: data("{}")))
        }

        guard case .failed(let underlying) = error else {
            Issue.record("expected a failed error, got \(String(describing: error))")
            return
        }
        #expect(underlying.code == .badServerResponse)
    }

    @Test
    func cookiePolicy() {
        let configuration = NetworkService.requestConfiguration()

        #expect(!configuration.httpShouldSetCookies)
        #expect(configuration.httpCookieAcceptPolicy == .never)
        #expect(configuration.httpCookieStorage == nil)
    }
}
