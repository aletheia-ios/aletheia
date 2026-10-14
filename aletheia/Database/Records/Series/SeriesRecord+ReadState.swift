//
//  SeriesRecord+ReadState.swift
//  aletheia
//
//  Created by Angelo Carasig on 10/8/2026.
//

import Foundation
import GRDB
import Tagged

extension SeriesRecord {
    static func markRead(_ seriesId: SeriesRecord.ID, at date: Date, db: Database) throws {
        let promoted =
            try SeriesRecord
            .filter(key: seriesId.rawValue)
            .filter(Columns.status != Status.reading.rawValue)
            .filter(Columns.status != Status.completed.rawValue)
            .updateAll(db, Columns.status.set(to: Status.reading.rawValue))

        if promoted > 0 {
            try SeriesEventRecord.record(.status, for: seriesId, at: date, in: db)
        }

        _ =
            try SeriesRecord
            .filter(key: seriesId.rawValue)
            .updateAll(db, Columns.lastReadDate.set(to: date))

        try SeriesTrackerRecord.enqueue(for: seriesId, status: .reading, in: db)
    }
}
