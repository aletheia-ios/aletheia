//
//  MangaBallSource+Content.swift
//  aletheia
//
//  Created by Angelo Carasig on 11/8/2026.
//

import Foundation
import SwiftSoup

extension MangaBallSource {
    func content(seriesSlug: String, chapterSlug: String) async throws -> [PageURL] {
        let (data, _) = try await requester.send(get(chapterURL(chapterSlug)), for: self)
        let html = String(decoding: data, as: UTF8.self)

        guard let match = html.firstMatch(of: /chapterImages\s*=\s*JSON\.parse\(`([^`]*)`\)/) else {
            throw URLError(.cannotParseResponse)
        }

        let urls = try JSONDecoder().decode([String].self, from: Data(String(match.1).utf8))

        return urls.enumerated().compactMap { index, value in
            URL(string: value).map { PageURL(index: index, url: $0) }
        }
    }
}
