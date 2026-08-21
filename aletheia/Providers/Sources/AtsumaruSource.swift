//
//  AtsumaruSource.swift
//  aletheia
//
//  Created by Angelo Carasig on 8/8/2026.
//

import Foundation

struct AtsumaruSource: SourceService {
    let network: NetworkConfiguration

    private static let cdn = URL(string: "https://cdn.atsu.moe")!
    private static let window = 30
    private static let shelfWindow = 40
    private static let shelfTypes = "Manga,Manwha,Manhua,OEL"

    static let novelMedium = "Novel"

    private static let queryFields = "title,englishTitle,otherNames,authors,acronyms"
    private static let queryWeights = "4,3,2,1,1"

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

// MARK: - Vocabulary

extension AtsumaruSource {
    static let tags: [SourceFilter.Option] = load("atsumaru-tags")

    private static func load(_ resource: String) -> [SourceFilter.Option] {
        guard let url = Bundle.main.url(forResource: resource, withExtension: "json"),
            let data = try? Data(contentsOf: url),
            let entries = try? JSONDecoder().decode([Entry].self, from: data)
        else {
            AppLog.shared.log(
                "vocabulary \(resource).json missing or unreadable", level: .warning,
                category: "source")
            return []
        }

        return entries.map {
            .init(id: $0.id, name: $0.name, sensitivity: $0.sensitive ? .suggestive : .none)
        }
    }

    private struct Entry: Decodable {
        let id: String
        let name: String
        let sensitive: Bool

        enum CodingKeys: String, CodingKey {
            case id, name
            case sensitive = "nsfw"
        }
    }
}

// MARK: - Search

extension AtsumaruSource {
    func search(_ query: SearchQuery) async throws -> SearchPage<SeriesStub> {
        if query.route == "recentlyUpdated" {
            return try await recentlyUpdated(page: query.page)
        }

        let response: Documents<Stub> = try await fetch(
            Self.searchURL(
                query, sort: resolvedSort(for: query), fields: Self.stubFields,
                gateOpen: allowsAdult(for: query))
        )

        let seen = query.page * Self.window
        return SearchPage(
            items: response.hits.map { Self.stub(from: $0.document) },
            next: seen < response.found ? query.page + 1 : nil
        )
    }

    private func recentlyUpdated(page: Int) async throws -> SearchPage<SeriesStub> {
        let response: HomeShelf = try await fetch(
            Self.api(
                "infinite/recentlyUpdated",
                [
                    .init(name: "page", value: String(max(0, page - 1))),
                    .init(name: "types", value: Self.shelfTypes),
                ]))

        let comics = response.items.filter { $0.medium != Self.novelMedium }
        return SearchPage(
            items: comics.map { item in
                SeriesStub(
                    slug: item.id,
                    title: item.title,
                    cover: Self.poster(item.mediumImage ?? item.image),
                    adult: item.isAdult ?? false
                )
            },
            next: response.items.count == Self.shelfWindow ? page + 1 : nil
        )
    }

    private static func stub(from document: Stub) -> SeriesStub {
        SeriesStub(
            slug: document.id,
            title: document.title,
            cover: poster(document.posterMedium ?? document.poster),
            adult: document.mbContentRating.map { $0 == pornographic } ?? (document.isAdult == true)
        )
    }
}

// MARK: - Details

extension AtsumaruSource {
    func details(seriesSlug: String) async throws -> SeriesDetail {
        let response: Documents<Detail> = try await fetch(
            Self.documentURL(id: seriesSlug)
        )
        guard let document = response.hits.first?.document else {
            throw URLError(.badServerResponse)
        }

        return SeriesDetail(
            slug: document.id,
            title: document.title,
            altTitles: document.otherNames ?? [],
            synopsis: document.synopsis ?? "",
            url: descriptor.baseURL
                .appendingPathComponent("manga")
                .appendingPathComponent(document.id),
            classification: Self.classification(document),
            publication: Self.publication(document.status),
            covers: [Self.poster(document.poster), Self.poster(document.posterMedium)]
                .compactMap { $0 },
            tags: document.tags ?? [],
            authors: await authors(for: document, seriesSlug: seriesSlug)
        )
    }

    private func authors(for document: Detail, seriesSlug: String) async -> [String] {
        if let authors = document.authors, !authors.isEmpty { return authors }

        let page: MangaPage? = try? await fetch(
            Self.api("manga/page", [.init(name: "id", value: seriesSlug)])
        )
        return page?.mangaPage.authors?.map(\.name) ?? []
    }

    private static func classification(_ document: Detail) -> Classification {
        switch document.mbContentRating {
        case "Safe": .Safe
        case "Suggestive": .Suggestive
        case "Erotica", "Pornographic": .Explicit
        default: document.isAdult == true ? .Explicit : .Unknown
        }
    }

    private static func publication(_ status: String?) -> Publication {
        switch status {
        case "Ongoing": .Ongoing
        case "Completed": .Completed
        case "Hiatus": .Hiatus
        case "Canceled": .Cancelled
        default: .Unknown
        }
    }
}

// MARK: - Chapters

extension AtsumaruSource {
    func chapters(seriesSlug: String) async throws -> [ChapterEntry] {
        async let listing: ChapterList = fetch(
            Self.api(
                "manga/allChapters",
                [
                    .init(name: "mangaId", value: seriesSlug)
                ]))
        async let page: MangaPage = fetch(
            Self.api(
                "manga/page",
                [
                    .init(name: "id", value: seriesSlug)
                ]))

        let (chapters, scanlators) = try await (listing.chapters, page.mangaPage.scanlators)
        let names = Dictionary(
            scanlators.map { ($0.id, $0.name) },
            uniquingKeysWith: { first, _ in first }
        )

        return chapters.map { chapter in
            ChapterEntry(
                slug: chapter.id,
                title: chapter.title ?? "",
                number: chapter.number ?? 0,
                language: .english,
                scanlator: chapter.scanlationMangaId.flatMap { names[$0] } ?? descriptor.name,
                url: descriptor.baseURL
                    .appendingPathComponent("manga")
                    .appendingPathComponent(seriesSlug)
                    .appendingPathComponent(chapter.id),
                publishedDate: chapter.createdAt.map { Date(timeIntervalSince1970: $0 / 1000) }
                    ?? .distantPast
            )
        }
    }
}

// MARK: - Content

extension AtsumaruSource {
    func content(seriesSlug: String, chapterSlug: String) async throws -> [PageURL] {
        let response: ReadChapter = try await fetch(
            Self.api(
                "read/chapter",
                [
                    .init(name: "mangaId", value: seriesSlug),
                    .init(name: "chapterId", value: chapterSlug),
                ]))

        guard !response.readChapter.pages.isEmpty else { throw SourceError.noPages }

        return response.readChapter.pages.compactMap { page in
            guard let url = Self.asset(page.image) else { return nil }
            return PageURL(
                index: page.number,
                url: url,
                size: page.width.flatMap { width in
                    page.height.map { PageSize(width: width, height: $0, exactness: .exact) }
                }
            )
        }
    }
}

// MARK: - Requests

extension AtsumaruSource {
    fileprivate func fetch<Model: Decodable>(_ url: URL) async throws -> Model {
        try await network.get(url: url, headers: ["Referer": descriptor.referer.absoluteString])
    }

    fileprivate static func api(_ path: String, _ items: [URLQueryItem]) -> URL {
        var components = URLComponents(
            url: URL(string: "https://atsu.moe/api")!.appendingPathComponent(path),
            resolvingAgainstBaseURL: false
        )!
        components.queryItems = items.isEmpty ? nil : items
        return components.url!
    }

    fileprivate static func collection(_ items: [URLQueryItem]) -> URL {
        var components = URLComponents(
            url: URL(string: "https://atsu.moe/collections/manga/documents/search")!,
            resolvingAgainstBaseURL: false
        )!
        components.queryItems = items
        return components.url!
    }

    fileprivate static let stubFields =
        "id,title,poster,posterSmall,posterMedium,mbContentRating,isAdult"
    fileprivate static let pornographic = "Pornographic"
    fileprivate static let detailFields =
        "id,title,otherNames,synopsis,poster,posterMedium,status,isAdult,mbContentRating,tags,authors"

    fileprivate static func documentURL(id: String) -> URL {
        collection([
            .init(name: "q", value: "*"),
            .init(name: "query_by", value: "title"),
            .init(name: "filter_by", value: "id:=\(quoted(id))"),
            .init(name: "include_fields", value: detailFields),
            .init(name: "per_page", value: "1"),
        ])
    }

    fileprivate static func searchURL(
        _ query: SearchQuery, sort: SortSelection?, fields: String, gateOpen: Bool
    ) -> URL {
        var items: [URLQueryItem] = [
            .init(name: "q", value: query.text?.isEmpty == false ? query.text! : "*"),
            .init(name: "query_by", value: queryFields),
            .init(name: "query_by_weights", value: queryWeights),
            .init(name: "include_fields", value: fields),
            .init(name: "per_page", value: String(window)),
            .init(name: "page", value: String(max(1, query.page))),
        ]

        if let sort = sort?.optionID, !sort.isEmpty {
            items.append(.init(name: "sort_by", value: sort))
        }

        var clauses = filters(query.filters)

        clauses.append("medium:!=\(quoted(novelMedium))")

        if !gateOpen, !query.filters.contains(where: { $0.id == "mbContentRating" }) {
            clauses.append("mbContentRating:!=\(quoted(pornographic))")
        }

        if !clauses.isEmpty {
            items.append(.init(name: "filter_by", value: clauses.joined(separator: " && ")))
        }

        return collection(items)
    }

    fileprivate static func filters(_ selections: [FilterSelection]) -> [String] {
        selections.flatMap { selection -> [String] in
            switch selection {
            case .multiSelect(let id, let included, let excluded):
                var clauses = included.map { "\(id):=\(quoted($0))" }
                if !excluded.isEmpty {
                    clauses.append("\(id):!=[\(excluded.map(quoted).joined(separator: ","))]")
                }
                return clauses

            case .select(let id, let optionID):
                return ["\(id):=\(quoted(optionID))"]

            case .number(let id, let value):
                return ["\(id):=\(value)"]

            case .text(let id, let value):
                return value.isEmpty ? [] : ["\(id):=\(quoted(value))"]
            }
        }
    }

    fileprivate static func quoted(_ value: String) -> String {
        "`\(value.replacingOccurrences(of: "`", with: ""))`"
    }

    fileprivate static func asset(_ path: String?) -> URL? {
        guard let path, !path.isEmpty else { return nil }
        if path.hasPrefix("http") { return URL(string: path) }

        var bare = Substring(path)
        while bare.hasPrefix("/") { bare = bare.dropFirst() }
        if bare.hasPrefix("static/") { bare = bare.dropFirst("static/".count) }

        return cdn.appending(path: "static").appending(path: String(bare))
    }

    fileprivate static func poster(_ path: String?) -> URL? {
        asset(path)
    }
}

// MARK: - Responses

extension AtsumaruSource {
    fileprivate struct Documents<Document: Decodable & Sendable>: Decodable, Sendable {
        let found: Int
        let hits: [Hit]

        struct Hit: Decodable, Sendable {
            let document: Document
        }
    }

    fileprivate struct Stub: Decodable, Sendable {
        let id: String
        let title: String
        let poster: String?
        let posterSmall: String?
        let posterMedium: String?
        let mbContentRating: String?
        let isAdult: Bool?
    }

    fileprivate struct HomeShelf: Decodable, Sendable {
        let items: [Item]

        struct Item: Decodable, Sendable {
            let id: String
            let title: String
            let image: String?
            let mediumImage: String?
            let isAdult: Bool?
            let medium: String?
        }
    }

    fileprivate struct Detail: Decodable, Sendable {
        let id: String
        let title: String
        let otherNames: [String]?
        let synopsis: String?
        let poster: String?
        let posterMedium: String?
        let status: String?
        let isAdult: Bool?
        let mbContentRating: String?
        let tags: [String]?
        let authors: [String]?
    }

    fileprivate struct ChapterList: Decodable, Sendable {
        let chapters: [Chapter]

        struct Chapter: Decodable, Sendable {
            let id: String
            let scanlationMangaId: String?
            let title: String?
            let number: Double?
            let createdAt: Double?
        }
    }

    fileprivate struct MangaPage: Decodable, Sendable {
        let mangaPage: Page

        struct Page: Decodable, Sendable {
            let scanlators: [Scanlator]
            let authors: [Author]?
        }

        struct Scanlator: Decodable, Sendable {
            let id: String
            let name: String
        }

        struct Author: Decodable, Sendable {
            let name: String
        }
    }

    fileprivate struct ReadChapter: Decodable, Sendable {
        let readChapter: Chapter

        struct Chapter: Decodable, Sendable {
            let pages: [Page]
        }

        struct Page: Decodable, Sendable {
            let image: String?
            let number: Int
            let width: Int?
            let height: Int?
        }
    }
}
