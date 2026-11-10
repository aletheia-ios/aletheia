//
//  SeriesEntry.swift
//  Aletheia
//
//  Created by Angelo Carasig on 6/8/2026.
//

import Foundation

enum SeriesEntry: Sendable, Hashable {
    case source(sourceSlug: String, stub: SeriesStub)
    case library(SeriesRecord.ID)
}
