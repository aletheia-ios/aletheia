//
//  WeebCentralSource.swift
//  aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import Foundation
import SwiftSoup

struct WeebCentralSource: SourceService {
    let network: NetworkConfiguration

    static let window = 32
    static let display = "Full Display"

    enum Selector {
        static let card = "article.bg-base-300"
        static let title = "a.line-clamp-1"
        static let cover = "img"
    }

    let descriptor = SourceDescriptor(
        slug: "weebcentral",
        name: "WeebCentral",
        description:
            "Explore Weeb Central for top manga titles, hidden gems, and the latest releases. Join our community of manga enthusiasts!",
        icon: .weebCentral,
        languages: [.english],
        baseURL: URL(string: "https://weebcentral.com")!,
        referer: URL(string: "https://weebcentral.com")!,
        supportedFilters: [
            .multiSelect(
                id: "included_status",
                name: "Status",
                options: [
                    .init(id: "Ongoing", name: "Ongoing"),
                    .init(id: "Complete", name: "Complete"),
                    .init(id: "Hiatus", name: "Hiatus"),
                    .init(id: "Canceled", name: "Cancelled"),
                ],
                canExclude: false
            ),
            .multiSelect(
                id: "included_type",
                name: "Type",
                options: [
                    .init(id: "Manga", name: "Manga"),
                    .init(id: "Manhwa", name: "Manhwa"),
                    .init(id: "Manhua", name: "Manhua"),
                    .init(id: "OEL", name: "OEL"),
                ],
                canExclude: false
            ),
            .multiSelect(
                id: "included_tag",
                name: "Tags",
                options: [
                    .init(id: "Action", name: "Action"),
                    .init(id: "Adult", name: "Adult", sensitivity: .suggestive),
                    .init(id: "Adventure", name: "Adventure"),
                    .init(id: "Comedy", name: "Comedy"),
                    .init(id: "Doujinshi", name: "Doujinshi"),
                    .init(id: "Drama", name: "Drama"),
                    .init(id: "Ecchi", name: "Ecchi", sensitivity: .suggestive),
                    .init(id: "Fantasy", name: "Fantasy"),
                    .init(id: "Gender Bender", name: "Gender Bender"),
                    .init(id: "Harem", name: "Harem"),
                    .init(id: "Hentai", name: "Hentai", sensitivity: .adult),
                    .init(id: "Historical", name: "Historical"),
                    .init(id: "Horror", name: "Horror"),
                    .init(id: "Isekai", name: "Isekai"),
                    .init(id: "Josei", name: "Josei"),
                    .init(id: "Lolicon", name: "Lolicon", sensitivity: .suggestive),
                    .init(id: "Martial Arts", name: "Martial Arts"),
                    .init(id: "Mature", name: "Mature", sensitivity: .suggestive),
                    .init(id: "Mecha", name: "Mecha"),
                    .init(id: "Mystery", name: "Mystery"),
                    .init(id: "Other", name: "Other"),
                    .init(id: "Psychological", name: "Psychological"),
                    .init(id: "Romance", name: "Romance"),
                    .init(id: "School Life", name: "School Life"),
                    .init(id: "Sci-fi", name: "Sci-fi"),
                    .init(id: "Seinen", name: "Seinen"),
                    .init(id: "Shotacon", name: "Shotacon", sensitivity: .suggestive),
                    .init(id: "Shoujo", name: "Shoujo"),
                    .init(id: "Shoujo Ai", name: "Shoujo Ai"),
                    .init(id: "Shounen", name: "Shounen"),
                    .init(id: "Shounen Ai", name: "Shounen Ai"),
                    .init(id: "Slice of Life", name: "Slice of Life"),
                    .init(id: "Smut", name: "Smut", sensitivity: .suggestive),
                    .init(id: "Sports", name: "Sports"),
                    .init(id: "Supernatural", name: "Supernatural"),
                    .init(id: "Tragedy", name: "Tragedy"),
                    .init(id: "Yaoi", name: "Yaoi", sensitivity: .suggestive),
                    .init(id: "Yuri", name: "Yuri"),
                ],
                canExclude: true
            ),
            .select(
                id: "official",
                name: "Official Release",
                options: [
                    .init(id: "Any", name: "Any"),
                    .init(id: "True", name: "Official only"),
                    .init(id: "False", name: "Scanlations only"),
                ]
            ),
            .select(
                id: "anime",
                name: "Has Anime",
                options: [
                    .init(id: "Any", name: "Any"),
                    .init(id: "True", name: "Adapted"),
                    .init(id: "False", name: "Not adapted"),
                ]
            ),
            .select(
                id: "adult",
                name: "Adult Content",
                options: [
                    .init(id: "False", name: "Exclude"),
                    .init(id: "True", name: "Include only", sensitivity: .adult),
                ]
            ),
        ],
        supportedSort: .init(
            options: [
                .init(id: "Best Match", name: "Best match"),
                .init(id: "Popularity", name: "Popularity"),
                .init(id: "Subscribers", name: "Subscribers"),
                .init(id: "Latest Updates", name: "Latest updates"),
                .init(id: "Recently Added", name: "Recently added"),
                .init(id: "Recently Added|Ascending", name: "Oldest added"),
                .init(id: "Alphabet|Ascending", name: "Title (A-Z)"),
                .init(id: "Alphabet", name: "Title (Z-A)"),
            ],
            defaultSort: "Best Match"
        )
    )

    var presets: [SourcePreset] {
        [
            .init(
                id: "popular", name: "Popular", subtitle: "Most read on WeebCentral", order: 0,
                sort: .init(optionID: "Popularity")),
            .init(
                id: "latest", name: "Latest Updates", subtitle: "Freshly released chapters",
                order: 1,
                sort: .init(optionID: "Latest Updates")),
            .init(
                id: "new", name: "New Releases", subtitle: "Recently added series", order: 2,
                sort: .init(optionID: "Recently Added")),
            .init(
                id: "subscribed", name: "Most Followed",
                subtitle: "Series with the most subscribers", order: 3,
                sort: .init(optionID: "Subscribers")),
        ]
    }
}
