//
//  NHentaiSource.swift
//  aletheia
//
//  Created by Angelo Carasig on 8/8/2026.
//

import Foundation

struct NHentaiSource: AuthenticatingSource {
    let requester: AuthRequester
    let network: NetworkConfiguration

    static let api = URL(string: "https://nhentai.net/api/v2")!
    static let images = URL(string: "https://i.nhentai.net")!
    static let thumbs = URL(string: "https://t.nhentai.net")!
    static let archive = URL(string: "https://nhcodes.everythingmoe.com")!

    let descriptor = SourceDescriptor(
        slug: "nhentai",
        name: "nhentai",
        description: "A large doujinshi and hentai archive. Adult only.",
        icon: .nhentai,
        languages: [.english, .japanese, .chinese],
        baseURL: URL(string: "https://nhentai.net")!,
        referer: URL(string: "https://nhentai.net")!,
        supportedFilters: Self.filters,
        supportedSort: .init(
            options: [
                .init(id: "popular", name: "Popular"),
                .init(id: "date", name: "Recent"),
                .init(id: "popular-today", name: "Popular today"),
                .init(id: "popular-week", name: "Popular this week"),
                .init(id: "popular-month", name: "Popular this month"),
            ],
            defaultSort: "popular"
        ),
        adultOnly: true,
        quotableSlug: true
    )

    var presets: [SourcePreset] {
        [
            .init(
                id: "new", name: "Recently Added", subtitle: "Freshly uploaded",
                order: 0, sort: .init(optionID: "date")),
            .init(
                id: "popular-today", name: "Popular Today", subtitle: "Most viewed in the last day",
                order: 1, sort: .init(optionID: "popular-today")),
            .init(
                id: "popular-week", name: "Popular This Week",
                subtitle: "Most viewed in the last week",
                order: 2, sort: .init(optionID: "popular-week")),
            .init(
                id: "popular-month", name: "Popular This Month",
                subtitle: "Most viewed in the last month",
                order: 3, sort: .init(optionID: "popular-month")),
            .init(
                id: "popular", name: "Popular All Time", subtitle: "Most viewed ever",
                order: 4, sort: .init(optionID: "popular")),
        ]
    }

    var pingURL: URL { Self.api }

    var specification: AuthSpecification {
        AuthSpecification(
            requirements: [.cookie(name: "cf_clearance")],
            challengeURL: descriptor.baseURL,
            userAgent: nil,
            maneuver: "Finish the check if you get one. Closes on its own.",
            interactive: true,
            pinChallengeURL: true
        )
    }
}
