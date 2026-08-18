//
//  ChapterRecord+ReadState.swift
//  aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import Foundation
import GRDB
import Tagged

extension ChapterRecord {
    static func apply(
        progress: Double? = nil,
        readDate: Date? = nil,
        toNumbers numbers: [Double],
        in seriesId: SeriesRecord.ID,
        monotonic: Bool = true,
        db: Database
    ) throws {
        guard !numbers.isEmpty else { return }

        var assignments: [ColumnAssignment] = []
        if let progress { assignments.append(Columns.progress.set(to: progress)) }
        if let readDate { assignments.append(Columns.lastReadDate.set(to: readDate)) }
        guard !assignments.isEmpty else { return }

        let origins =
            try OriginRecord
            .filter(OriginRecord.Columns.seriesId == seriesId.rawValue)
            .select(OriginRecord.Columns.id, as: OriginRecord.ID.self)
            .fetchAll(db)
        guard !origins.isEmpty else { return }

        var request =
            ChapterRecord
            .filter(origins.contains(Columns.originId))
            .filter(numbers.contains(Columns.number))

        if monotonic, let progress {
            request = request.filter(Columns.progress < progress)
        }

        try request.updateAll(db, assignments)
    }
}
