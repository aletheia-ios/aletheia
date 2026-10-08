//
//  ManifestServer.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 6/10/2026.
//

import Foundation
@testable import aletheia

final class ManifestServer: NetworkConfiguration {
    private let body: Data?

    init(_ json: String?) {
        body = json.map { Data($0.utf8) }
    }

    func get<Model: Decodable>(url: URL, headers: [String: String]?) async throws -> Model {
        try JSONDecoder().decode(Model.self, from: try await get(url: url, headers: headers))
    }

    func get(url: URL, headers: [String: String]?) async throws -> Data {
        guard let body else { throw NetworkError.offline }
        return body
    }

    func post<Request: Encodable, Response: Decodable>(
        url: URL, body: Request, headers: [String: String]?
    ) async throws -> Response {
        throw NetworkError.offline
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        throw NetworkError.offline
    }
}
