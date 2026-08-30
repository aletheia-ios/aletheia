//
//  ScansGGSource+Chapters.swift
//  aletheia
//
//  Created by Angelo Carasig on 8/8/2026.
//

import Foundation

extension ScansGGSource {
    func chapters(seriesSlug: String) async throws -> [ChapterEntry] {
        async let rowsTask: [ChapterDTO] = get(
            "chapters", [.init(name: "series_id", value: seriesSlug)])
        async let groupsTask: [GroupDTO] = get("groups", [])

        let (rows, groups) = try await (rowsTask, groupsTask)
        let names = Dictionary(
            groups.map { ($0.id, $0.title) }, uniquingKeysWith: { first, _ in first })

        return rows.map { row in
            ChapterEntry(
                slug: String(row.id),
                title: row.title ?? "",
                number: row.number ?? 0,
                language: row.language.flatMap(LanguageCode.init) ?? .english,
                scanlator: row.groupID.flatMap { names[$0] } ?? descriptor.name,
                url: descriptor.baseURL
                    .appendingPathComponent("series")
                    .appendingPathComponent(seriesSlug)
                    .appendingPathComponent(String(row.id)),
                publishedDate: Self.date(from: row.createdAt)
            )
        }
    }
}
