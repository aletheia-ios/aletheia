//
//  HentaiNexusSource.swift
//  aletheia
//
//  Created by Angelo Carasig on 30/8/2026.
//

import Foundation
import SwiftSoup

struct HentaiNexusSource: SourceService {
    let network: NetworkConfiguration

    enum Selector {
        static let card = "div.column"
        static let cardLink = "a[href^=/view/]"
        static let cardTitle = "p.card-header-title"
        static let cardCover = "div.card-image img"
        static let next = "a.pagination-next[href]"
        static let details = "table.view-page-details"
        static let detailRow = "td.viewcolumn"
        static let title = "h1.title"
        static let cover = "figure.image img"
        static let tag = "span.tag a"
        static let reader = "script:containsData(initReader)"
    }

    enum Route {
        static let popular = "popular"
        static let hot = "hot"
    }

    let descriptor = SourceDescriptor(
        slug: "hentainexus",
        name: "HentaiNexus",
        description: "English-translated doujinshi and hentai, in high-quality scans. Adult only.",
        icon: .hentaiNexus,
        languages: [.english],
        baseURL: URL(string: "https://hentainexus.com")!,
        referer: URL(string: "https://hentainexus.com")!,
        supportedFilters: Self.filters,
        supportedSort: .init(
            options: [.init(id: "recent", name: "Recently Added")],
            defaultSort: "recent"
        ),
        adultOnly: true,
        quotableSlug: true
    )

    var presets: [SourcePreset] {
        [
            .init(
                id: "popular", name: "Popular", subtitle: "Most favourited",
                order: 0, route: Route.popular),
            .init(
                id: "hot", name: "Hot Now", subtitle: "Trending this moment",
                order: 1, route: Route.hot),
        ]
    }

    var pingURL: URL { descriptor.baseURL.appendingPathComponent("explore/categories/tag") }
}
