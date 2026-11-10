//
//  MigrationEntry.swift
//  Aletheia
//
//  Created by Angelo Carasig on 18/8/2026.
//

import Foundation
import Tagged

protocol MigrationEntry: Identifiable, Sendable, Hashable {
    var title: String { get }
    var cover: URL? { get }
    var existingSeriesId: SeriesRecord.ID? { get }
    var subtitle: String? { get }
    var attachedSourceSlugs: Set<String> { get }
    var coverSourceID: Int64? { get }
}

extension MigrationEntry {
    var coverSourceID: Int64? { nil }
    var subtitle: String? { nil }
    var attachedSourceSlugs: Set<String> { [] }
}
