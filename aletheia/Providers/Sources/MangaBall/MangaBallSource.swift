//
//  MangaBallSource.swift
//  aletheia
//
//  Created by Angelo Carasig on 11/8/2026.
//

import Foundation
import SwiftSoup

struct MangaBallSource: SourceService, AuthenticatingSource {
    let requester: AuthRequester

    static let api = URL(string: "https://mangaball.net/api/v1")!

    static let denied: Set<String> = ["system"]

    enum Selector {
        static let title = "#comicDetail h6"
        static let altTitles = "#comicDetail div.alternate-name-container"
        static let cover = "img.featured-cover"
        static let synopsis = "#descriptionContent p"
        static let tags = "#comicDetail span[data-tag-id]"
        static let authors = "#comicDetail span[data-person-id]"
        static let status = "span.badge-status"
    }

    let descriptor = SourceDescriptor(
        slug: "mangaball",
        name: "MangaBall",
        description:
            "Aggregator for manga, manhwa and manhua pulled from a bunch of scanlation sites.",
        icon: .mangaBall,
        languages: [.english, .chinese],
        baseURL: URL(string: "https://mangaball.net")!,
        referer: URL(string: "https://mangaball.net")!,
        supportedFilters: [
            .multiSelect(id: "tags", name: "Tags", options: Tag.options, canExclude: true),
            .select(
                id: "tag_included_mode",
                name: "Include Tags Matching",
                options: [
                    .init(id: "and", name: "All"),
                    .init(id: "or", name: "Any"),
                ]
            ),
            .select(
                id: "tag_excluded_mode",
                name: "Exclude Tags Matching",
                options: [
                    .init(id: "and", name: "All"),
                    .init(id: "or", name: "Any"),
                ]
            ),
            .select(
                id: "demographic",
                name: "Demographic",
                options: [
                    .init(id: "shounen", name: "Shounen"),
                    .init(id: "shoujo", name: "Shoujo"),
                    .init(id: "seinen", name: "Seinen"),
                    .init(id: "josei", name: "Josei"),
                    .init(id: "yuri", name: "Yuri", sensitivity: .suggestive),
                ]
            ),
            .select(
                id: "publicationStatus",
                name: "Status",
                options: [
                    .init(id: "ongoing", name: "Ongoing"),
                    .init(id: "completed", name: "Completed"),
                    .init(id: "hiatus", name: "Hiatus"),
                    .init(id: "cancelled", name: "Cancelled"),
                ]
            ),
            .select(
                id: "originalLanguages",
                name: "Original Language",
                options: [
                    .init(id: "en", name: "English"),
                    .init(id: "jp", name: "Japanese"),
                    .init(id: "kr", name: "Korean"),
                    .init(id: "zh", name: "Chinese"),
                ]
            ),
            .select(
                id: "adult",
                name: "Adult Content",
                options: [.init(id: "included", name: "Included", sensitivity: .adult)]
            ),
        ],
        supportedSort: .init(
            options: [
                .init(id: "updated_chapters_desc", name: "Latest Chapters"),
                .init(id: "updated_chapters_asc", name: "Longest Without a Chapter"),
                .init(id: "created_at_desc", name: "Recently Added"),
                .init(id: "created_at_asc", name: "Oldest Added"),
                .init(id: "name_asc", name: "Title (A-Z)"),
                .init(id: "name_desc", name: "Title (Z-A)"),
                .init(id: "views_desc", name: "Most Viewed"),
                .init(id: "views_asc", name: "Least Viewed"),
                .init(id: "updated_at_asc", name: "Least Recently Updated"),
            ],
            defaultSort: "updated_chapters_desc"
        )
    )

    var presets: [SourcePreset] {
        [
            .init(
                id: "latest", name: "Latest Updates", subtitle: "New chapters",
                order: 0,
                sort: .init(optionID: "updated_chapters_desc")),
            .init(
                id: "new", name: "Recently Added", subtitle: "New series in the library", order: 1,
                sort: .init(optionID: "created_at_desc")),
            .init(
                id: "popular", name: "Most Viewed", subtitle: "All-time views", order: 2,
                sort: .init(optionID: "views_desc")),
            .init(
                id: "alphabetical", name: "Browse A-Z", subtitle: "Everything by title",
                order: 3,
                sort: .init(optionID: "name_asc")),
        ]
    }

    var pingURL: URL { descriptor.baseURL.appendingPathComponent("robots.txt") }

    var specification: AuthSpecification {
        AuthSpecification(
            requirements: [
                .cookie(name: "PHPSESSID"),
                .cookie(name: "cf_clearance", optional: true),
                .meta(name: "csrf-token", header: "X-CSRF-TOKEN"),
            ],
            challengeURL: descriptor.baseURL.appendingPathComponent("error/404"),
            userAgent: nil,
            maneuver: "Complete the check if one appears. This window closes automatically.",
            interactive: true,
            pinChallengeURL: true
        )
    }

    func isChallenge(response: HTTPURLResponse, body: Data) -> Bool {
        let text = String(decoding: body, as: UTF8.self)
        if text.contains("Malicious payload detected") { return false }
        if text.contains("CSRF token validation failed") { return true }
        return isCloudflareChallenge(response: response, body: body)
    }
}
