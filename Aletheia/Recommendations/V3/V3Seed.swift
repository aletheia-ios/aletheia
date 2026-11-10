//
//  V3Seed.swift
//  Aletheia
//
//  Created by Angelo Carasig on 6/10/2026.
//

import Foundation

struct V3Seed: Sendable, Equatable {
    var titles: [String] = []
    var tags: [String] = []
    var creators: [String] = []
    var synopsis = ""
    var type: CatalogType = .manga
    var classification: Classification = .Unknown
    var publication: Publication = .Unknown
    var year: Int?
    var chapters: Int?
    var cover: URL?
}
