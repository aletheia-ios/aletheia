//
//  ScansGGSource.swift
//  aletheia
//
//  Created by Angelo Carasig on 8/8/2026.
//

import Foundation

struct ScansGGSource: SourceService {
    let network: NetworkConfiguration

    static let api = URL(string: "https://api.scans.gg")!
    static let cdn = URL(string: "https://cdn.scans.gg/uploads")!
    static let limit = 21

    static let shelfLimit = 14
    static let shelfFetch = 28

    let descriptor = SourceDescriptor(
        slug: "scansgg",
        name: "Scans.gg",
        description:
            "Read endless series. A community-run library of manhwa, manhua and manga, uploaded and translated by scanlation groups.",
        icon: .scansGG,
        languages: [.english],
        baseURL: URL(string: "https://scans.gg")!,
        referer: URL(string: "https://scans.gg")!,
        supportedFilters: [
            .multiSelect(
                id: "q_type",
                name: "Type",
                options: [
                    .init(id: "1", name: "Comic"),
                    .init(id: "2", name: "Manga"),
                    .init(id: "3", name: "Manhwa"),
                    .init(id: "4", name: "Manhua"),
                    .init(id: "5", name: "Mangatoon"),
                    .init(id: "6", name: "Webtoon"),
                    .init(id: "7", name: "One Shot"),
                    .init(id: "8", name: "Doujinshi"),
                ],
                canExclude: false
            ),
            .multiSelect(
                id: "q_status",
                name: "Status",
                options: [
                    .init(id: "1", name: "Ongoing"),
                    .init(id: "2", name: "Completed"),
                    .init(id: "3", name: "Hiatus"),
                    .init(id: "4", name: "Dropped"),
                    .init(id: "6", name: "Paused"),
                    .init(id: "7", name: "Cancelled"),
                ],
                canExclude: false
            ),
            .multiSelect(
                id: "q_tags",
                name: "Tags",
                options: Tag.options,
                canExclude: true
            ),
        ],
        supportedSort: .init(
            options: [.init(id: "recent", name: "Recently Added")],
            defaultSort: "recent"
        )
    )

    var presets: [SourcePreset] {
        [
            .init(
                id: "popular-daily", name: "Trending Today",
                subtitle: "Most read in the last 24 hours", order: 0, route: "popular:daily"),
            .init(
                id: "latest", name: "Latest Updates",
                subtitle: "Freshly released chapters", order: 1, route: "latest"),
            .init(
                id: "new", name: "New Series",
                subtitle: "Recently added to the catalogue", order: 2),
            .init(
                id: "popular-monthly", name: "Popular This Month",
                subtitle: "Most read over the past month", order: 3, route: "popular:monthly"),
            .init(
                id: "popular-alltime", name: "Popular All Time",
                subtitle: "The catalogue's most read", order: 4, route: "popular:1year"),
        ]
    }
}
