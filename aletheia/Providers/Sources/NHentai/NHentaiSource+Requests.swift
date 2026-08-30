//
//  NHentaiSource+Requests.swift
//  aletheia
//
//  Created by Angelo Carasig on 8/8/2026.
//

import Foundation

extension NHentaiSource {
    static func url(_ path: String, _ items: [URLQueryItem]) -> URL {
        var components = URLComponents(
            url: api.appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        components.queryItems = items.isEmpty ? nil : items
        return components.url!
    }

    func get<Model: Decodable>(_ url: URL) async throws -> Model {
        let data = try await fetch(url)
        return try JSONDecoder().decode(Model.self, from: data)
    }
}
