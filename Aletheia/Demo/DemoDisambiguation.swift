//
//  DemoDisambiguation.swift
//  Aletheia
//
//  Created by Angelo Carasig on 10/11/2026.
//

#if DEBUG
    import Foundation
    import GRDB
    import Tagged

    extension DetailsComposer {
        private static let disambiguations: [(scope: String, count: Int, started: Bool?)] = [
            ("details-disambiguate", 2, nil),
            ("details-disambiguate-none-started", 2, false),
            ("details-disambiguate-single", 1, false),
            ("details-disambiguate-single-started", 1, true),
        ]

        func demoCandidates() async -> [SeriesRecord.ID]? {
            guard let variant = Self.disambiguations.first(where: { DemoMode.holds($0.scope) })
            else { return nil }

            let read = RichfulEntryView.Columns.readChapterCount.name
            let filter = variant.started.map { "WHERE \(read) \($0 ? ">" : "=") 0" } ?? ""
            let sql = """
                SELECT \(RichfulEntryView.Columns.seriesId.name) FROM \(RichfulEntryView.databaseTableName)
                \(filter) ORDER BY \(RichfulEntryView.Columns.seriesId.name) LIMIT \(variant.count)
                """

            return try? await database.reader.read { db in
                try Int64.fetchAll(db, sql: sql)
            }.map { SeriesRecord.ID(rawValue: $0) }
        }
    }
#endif
