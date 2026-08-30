//
//  ToonilySource.swift
//  aletheia
//
//  Created by Angelo Carasig on 9/8/2026.
//

import Foundation
import SwiftSoup

struct ToonilySource: SourceService, AuthenticatingSource {
    let requester: AuthRequester

    static let seriesPath = "serie"
    static let matureCookie = "toonily-mature=1"

    enum Selector {
        static let card = "div.page-item-detail.manga"
        static let cardLink = "div.post-title a"
        static let noResults = ".no-posts"
        static let title = "div.post-title h3, div.post-title h1, #manga-title > h1"
        static let synopsis = "div.content-area div.summary__content"
        static let author = "div.author-content > a"
        static let artist = "div.artist-content > a"
        static let status = "div.summary-content"
        static let genres = "div.genres-content a"
        static let cover = "div.summary_image img"
        static let chapterRow = "li.wp-manga-chapter"
        static let chapterDate = "span.chapter-release-date"
        static let pageImage =
            "div.page-break img, li.blocks-gallery-item img, .reading-content .text-left:not(:has(.blocks-gallery-item)) img"
        static let protector = "#chapter-protector-data"
    }

    let descriptor = SourceDescriptor(
        slug: "toonily",
        name: "Toonily",
        description:
            "Read Korean webtoons and manhwa online in English - romance, drama and action titles updated daily.",
        icon: .toonily,
        languages: [.english],
        baseURL: URL(string: "https://toonily.com")!,
        referer: URL(string: "https://toonily.com")!,
        supportedFilters: [
            .text(id: "author", name: "Writer"),
            .text(id: "artist", name: "Artist"),
            .multiSelect(
                id: "genre",
                name: "Genres",
                options: [
                    .init(id: "action", name: "Action"),
                    .init(id: "adventure", name: "Adventure"),
                    .init(id: "comedy", name: "Comedy"),
                    .init(id: "crime", name: "Crime"),
                    .init(id: "drama", name: "Drama"),
                    .init(id: "fantasy", name: "Fantasy"),
                    .init(id: "gossip", name: "Gossip"),
                    .init(id: "historical", name: "Historical"),
                    .init(id: "horror", name: "Horror"),
                    .init(id: "isekai", name: "Isekai"),
                    .init(id: "josei", name: "Josei"),
                    .init(id: "magic", name: "Magic"),
                    .init(id: "mature", name: "Mature", sensitivity: .adult),
                    .init(id: "mystery", name: "Mystery"),
                    .init(id: "psychological", name: "Psychological"),
                    .init(id: "romance", name: "Romance"),
                    .init(id: "school-life", name: "School Life"),
                    .init(id: "scifi-webtoon", name: "Sci-Fi"),
                    .init(id: "seinen", name: "Seinen"),
                    .init(id: "shoujo", name: "Shoujo"),
                    .init(id: "shounen", name: "Shounen"),
                    .init(id: "slice-of-life", name: "Slice of Life"),
                    .init(id: "sports", name: "Sports"),
                    .init(id: "supernatural", name: "Supernatural"),
                    .init(id: "thriller", name: "Thriller"),
                    .init(id: "tragedy", name: "Tragedy"),
                    .init(id: "villainess", name: "Villainess"),
                    .init(id: "wuxia", name: "Wuxia"),
                    .init(id: "yaoi", name: "Yaoi", sensitivity: .suggestive),
                    .init(id: "yuri", name: "Yuri"),
                ],
                canExclude: false
            ),
            .select(
                id: "op",
                name: "Genre Inclusion",
                options: [
                    .init(id: "any", name: "Any"),
                    .init(id: "all", name: "All"),
                ]
            ),
            .multiSelect(
                id: "status",
                name: "Status",
                options: [
                    .init(id: "on-going", name: "Ongoing"),
                    .init(id: "end", name: "Completed"),
                    .init(id: "on-hold", name: "Hiatus"),
                    .init(id: "canceled", name: "Cancelled"),
                ],
                canExclude: false
            ),
            .select(
                id: "mature",
                name: "Mature Content",
                options: [
                    .init(id: "included", name: "Included", sensitivity: .adult),
                    .init(id: "only", name: "Only", sensitivity: .adult),
                ]
            ),
        ],
        supportedSort: .init(
            options: [
                .init(id: "relevance", name: "Best match"),
                .init(id: "latest", name: "Latest update"),
                .init(id: "new-manga", name: "Recently added"),
                .init(id: "alphabet", name: "Title (A-Z)"),
                .init(id: "rating", name: "Top rated"),
                .init(id: "trending", name: "Trending"),
                .init(id: "views", name: "Most viewed"),
            ],
            defaultSort: "relevance"
        )
    )

    var presets: [SourcePreset] {
        [
            .init(
                id: "latest", name: "Latest Updates", subtitle: "Freshly released chapters",
                order: 0,
                sort: .init(optionID: "latest")),
            .init(
                id: "new", name: "Recently Added", subtitle: "New series on Toonily", order: 1,
                sort: .init(optionID: "new-manga")),
            .init(
                id: "rating", name: "Top Rated", subtitle: "Highest rated by readers", order: 2,
                sort: .init(optionID: "rating")),
            .init(
                id: "popular", name: "Most Viewed", subtitle: "Most read of all time", order: 3,
                sort: .init(optionID: "views")),
            .init(
                id: "trending", name: "Trending This Week", subtitle: "Hot in the last seven days",
                order: 4,
                sort: .init(optionID: "trending")),
        ]
    }

    var pingURL: URL { descriptor.baseURL.appendingPathComponent("robots.txt") }

    var specification: AuthSpecification {
        AuthSpecification(
            requirements: [.cookie(name: "cf_clearance")],
            challengeURL: descriptor.baseURL,
            userAgent: nil,
            maneuver: "Complete the check if one appears. This window closes automatically.",
            interactive: true
        )
    }
}
