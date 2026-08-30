//
//  HentaiNexusSource+Content.swift
//  aletheia
//
//  Created by Angelo Carasig on 30/8/2026.
//

import Foundation
import SwiftSoup

extension HentaiNexusSource {
    func content(seriesSlug: String, chapterSlug: String) async throws -> [PageURL] {
        let url = descriptor.baseURL.appendingPathComponent("read/\(chapterSlug)")
        let document = try SwiftSoup.parse(try await html(at: url))

        guard let script = try document.select(Selector.reader).first()?.data(),
            let blob = Self.blob(in: script)
        else { throw URLError(.cannotParseResponse) }

        let payload = try JSONDecoder().decode(
            [Page].self, from: try Decoder.decode(blob))

        return payload
            .filter { $0.type == "image" }
            .enumerated()
            .compactMap { index, page in
                (page.fallback ?? page.avif).flatMap(URL.init(string:))
                    .map { PageURL(index: index, url: $0) }
            }
    }

    private static func blob(in script: String) -> String? {
        guard let opening = script.range(of: "initReader(\"") else { return nil }
        let rest = script[opening.upperBound...]
        guard let closing = rest.range(of: "\"") else { return nil }
        return String(rest[..<closing.lowerBound])
    }

    private struct Page: Decodable {
        let type: String
        let avif: String?
        let fallback: String?

        enum CodingKeys: String, CodingKey {
            case type
            case avif = "image_avif"
            case fallback = "image_fallback"
        }
    }
}
