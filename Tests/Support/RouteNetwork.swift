//
//  RouteNetwork.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Synchronization

@testable import Aletheia

final class RouteNetwork: NetworkConfiguration {
    private let routes = Mutex<[String: [StubNetwork.Reply]]>([:])
    private let log = Mutex<[URLRequest]>([])

    var requests: [URLRequest] { log.withLock { $0 } }

    func serve(_ method: String, _ path: String, _ replies: StubNetwork.Reply...) {
        serve(method, path, replies: replies)
    }

    func serve(_ method: String, _ path: String, replies: [StubNetwork.Reply]) {
        routes.withLock { $0["\(method) \(path)"] = replies }
    }

    func serve(_ method: String, _ path: String, status: Int = 200, json: String) {
        serve(method, path, StubNetwork.Reply(status: status, body: Data(json.utf8)))
    }

    func requests(_ method: String, _ path: String) -> [URLRequest] {
        requests.filter { ($0.httpMethod ?? "GET") == method && $0.url?.path() == path }
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        log.withLock { $0.append(request) }
        guard let url = request.url else { throw NetworkError.offline }
        let key = "\(request.httpMethod ?? "GET") \(url.path())"
        let reply = routes.withLock { routes -> StubNetwork.Reply? in
            guard var queue = routes[key], let first = queue.first else { return nil }
            if queue.count > 1 {
                queue.removeFirst()
                routes[key] = queue
            }
            return first
        }
        guard let reply else { throw NetworkError.offline }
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

extension URLRequest {
    var queryFields: [String: [String]] {
        guard let url,
            let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
        else { return [:] }
        return Dictionary(grouping: items, by: \.name).mapValues { $0.compactMap(\.value) }
    }

    var formFields: [String: String] {
        var components = URLComponents()
        components.percentEncodedQuery = httpBody.flatMap { String(data: $0, encoding: .utf8) }
        return Dictionary(
            (components.queryItems ?? []).map { ($0.name, $0.value ?? "") },
            uniquingKeysWith: { _, last in last })
    }

    var jsonBody: [String: Any] {
        httpBody.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
    }
}
