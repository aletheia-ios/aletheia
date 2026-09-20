//
//  StubNetwork.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Synchronization
@testable import aletheia

final class StubNetwork: NetworkConfiguration {
    struct Reply: Sendable {
        var status: Int = 200
        var body: Data = Data()
        var headers: [String: String] = [:]
    }

    private let replies: Mutex<[URL: Reply]>
    private let log = Mutex<[URLRequest]>([])

    init(_ replies: [URL: Reply] = [:]) {
        self.replies = Mutex(replies)
    }

    var requests: [URLRequest] { log.withLock { $0 } }

    func serve(_ url: URL, _ reply: Reply) {
        replies.withLock { $0[url] = reply }
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        log.withLock { $0.append(request) }
        guard let url = request.url, let reply = replies.withLock({ $0[url] }) else {
            throw NetworkError.offline
        }
        let response = HTTPURLResponse(
            url: url, statusCode: reply.status, httpVersion: nil, headerFields: reply.headers)!
        return (reply.body, response)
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
