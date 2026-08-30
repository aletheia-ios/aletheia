//
//  ScansGGSource+Requests.swift
//  aletheia
//
//  Created by Angelo Carasig on 8/8/2026.
//

import Foundation

extension ScansGGSource {
    func get<Model: Decodable & Sendable>(_ path: String, _ items: [URLQueryItem])
        async throws -> Model
    {
        var components = URLComponents(
            url: Self.api.appendingPathComponent(path),
            resolvingAgainstBaseURL: false
        )!
        components.queryItems = items.isEmpty ? nil : items

        guard let url = components.url else { throw URLError(.badURL) }

        let envelope: Envelope<Model> = try await network.get(
            url: url,
            headers: ["Referer": descriptor.referer.absoluteString]
        )

        return envelope.data
    }

    static func cover(_ file: String?) -> URL? {
        guard let file, !file.isEmpty else { return nil }
        return cdn.appendingPathComponent("covers").appendingPathComponent(file)
    }

    static func page(chapter: String, path: String) -> URL? {
        guard !path.isEmpty else { return nil }
        return cdn.appendingPathComponent("pages").appendingPathComponent(chapter)
            .appendingPathComponent(path)
    }

    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter
    }()

    static func date(from value: String?) -> Date {
        guard let value else { return .distantPast }
        return formatter.date(from: value) ?? .distantPast
    }
}
