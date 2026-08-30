//
//  AtsumaruSource.swift
//  aletheia
//
//  Created by Angelo Carasig on 8/8/2026.
//

import Foundation

struct AtsumaruSource: SourceService {
    let network: NetworkConfiguration

    static let cdn = URL(string: "https://cdn.atsu.moe")!
    static let window = 30
    static let shelfWindow = 40
    static let shelfTypes = "Manga,Manwha,Manhua,OEL"

    static let novelMedium = "Novel"

    static let queryFields = "title,englishTitle,otherNames,authors,acronyms"
    static let queryWeights = "4,3,2,1,1"

    let descriptor = SourceDescriptor(
        slug: "atsumaru",
        name: "Atsumaru",
        description:
            "Read, track and download thousands of Manga, Manhwa and Manhua series all Ad-Free on Atsumaru.",
        icon: .atsumaru,
        languages: [.english],
        baseURL: URL(string: "https://atsu.moe")!,
        referer: URL(string: "https://atsu.moe")!,
        supportedFilters: [
            .multiSelect(
                id: "genreIds",
                name: "Genres",
                options: [
                    .init(id: "39", name: "Action"),
                    .init(id: "46", name: "Adult", sensitivity: .suggestive),
                    .init(id: "37", name: "Adventure"),
                    .init(id: "180", name: "Boys Love"),
                    .init(id: "6", name: "Comedy"),
                    .init(id: "31", name: "Drama"),
                    .init(id: "36", name: "Fantasy"),
                    .init(id: "4", name: "Girls Love"),
                    .init(id: "10", name: "Hentai", sensitivity: .adult),
                    .init(id: "45", name: "Historical"),
                    .init(id: "44", name: "Horror"),
                    .init(id: "29", name: "Martial Arts"),
                    .init(id: "32", name: "Mystery"),
                    .init(id: "18", name: "Psychological"),
                    .init(id: "9", name: "Romance"),
                    .init(id: "1", name: "Sci-Fi"),
                    .init(id: "7", name: "Slice of Life"),
                    .init(id: "41", name: "Smut", sensitivity: .suggestive),
                    .init(id: "22", name: "Supernatural"),
                    .init(id: "19", name: "Thriller"),
                    .init(id: "5", name: "Tragedy"),
                ],
                canExclude: true
            ),
            .multiSelect(
                id: "type",
                name: "Type",
                options: [
                    .init(id: "Manga", name: "Manga"),
                    .init(id: "Manwha", name: "Manhwa"),
                    .init(id: "Manhua", name: "Manhua"),
                    .init(id: "OEL", name: "OEL"),
                ],
                canExclude: false
            ),
            .multiSelect(
                id: "status",
                name: "Status",
                options: [
                    .init(id: "Ongoing", name: "Ongoing"),
                    .init(id: "Completed", name: "Completed"),
                    .init(id: "Hiatus", name: "Hiatus"),
                    .init(id: "Canceled", name: "Cancelled"),
                ],
                canExclude: false
            ),
            .multiSelect(
                id: "tagIds",
                name: "Tags",
                options: AtsumaruSource.tags,
                canExclude: true
            ),
            .multiSelect(
                id: "mbContentRating",
                name: "Content Rating",
                options: [
                    .init(id: "Safe", name: "Safe"),
                    .init(id: "Suggestive", name: "Suggestive"),
                    .init(id: "Erotica", name: "Erotica", sensitivity: .suggestive),
                    .init(id: "Pornographic", name: "Pornographic", sensitivity: .adult),
                ],
                canExclude: false
            ),
            .number(id: "year", name: "Year"),
        ],
        supportedSort: .init(
            options: [
                .init(id: "", name: "Best match"),
                .init(id: "views:desc", name: "Popularity"),
                .init(id: "trending:desc", name: "Trending"),
                .init(id: "dateAdded:desc", name: "Recently added"),
                .init(id: "releaseDate:desc", name: "Release date"),
                .init(id: "mbRating:desc", name: "Top rated"),
                .init(id: "title:asc", name: "Title (A-Z)"),
            ],
            defaultSort: ""
        )
    )

    var presets: [SourcePreset] {
        [
            .init(
                id: "new", name: "Recently Added", subtitle: "Newest to the catalogue", order: 0,
                sort: .init(optionID: "dateAdded:desc")),
            .init(
                id: "updated", name: "Recently Updated", subtitle: "Freshly released chapters",
                order: 1,
                route: "recentlyUpdated"),
            .init(
                id: "trending", name: "Trending", subtitle: "Climbing right now", order: 2,
                sort: .init(optionID: "trending:desc")),
            .init(
                id: "popular", name: "Popular", subtitle: "Most read on Atsumaru", order: 3,
                sort: .init(optionID: "views:desc")),
            .init(
                id: "top", name: "Top Rated", subtitle: "Highest rated series", order: 4,
                sort: .init(optionID: "mbRating:desc")),
        ]
    }
}
