//
//  FakeSource.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
@testable import aletheia

struct FakeSource: SourceService {
    var descriptor: SourceDescriptor
    var capabilities: Set<SourceCapability> = []
    var presets: [SourcePreset] = []
    var missingSettings: [SourceSetting] = []

    var stubs: [SeriesStub] = []
    var detail: SeriesDetail?
    var entries: [ChapterEntry] = []
    var pages: [PageURL] = []
    var failure: (any Error)?
    var revalidation: ChapterRevalidation = .unchanged

    init(
        slug: String = "moe.test.source",
        name: String? = nil,
        rating: ContentRating = .mixed,
        filters: [SourceFilter] = [],
        filterFile: URL? = nil,
        sort: SourceFilter.Sort = .init(options: [], defaultSort: "latest")
    ) {
        descriptor = SourceDescriptor(
            slug: slug, name: name ?? slug, description: "", version: "1.0.0",
            contractVersion: ContractVersion(major: 1, minor: 0), icon: nil, languages: [.english],
            baseURL: Seed.url, referer: Seed.url, pingURL: nil, hosts: ["example.test"],
            rateLimit: nil, contentRating: rating,
            filters: filterFile.map(SourceFilters.init(contentsOf:)) ?? SourceFilters(filters),
            supportedSort: sort, presets: [], settings: [], quotableSlug: false)
    }

    func search(_ query: SearchQuery) async throws -> SearchPage<SeriesStub> {
        if let failure { throw failure }
        return SearchPage(items: stubs, next: nil)
    }

    func details(seriesSlug: String) async throws -> SeriesDetail {
        if let failure { throw failure }
        guard let detail else { throw NetworkError.offline }
        return detail
    }

    func chapters(seriesSlug: String) async throws -> [ChapterEntry] {
        if let failure { throw failure }
        return entries
    }

    func content(seriesSlug: String, chapterSlug: String) async throws -> [PageURL] {
        pages
    }

    func pingURL() async -> URL {
        Seed.url
    }
}

extension FakeSource: RevalidatingSource {
    func chapters(seriesSlug: String, stored: Int) async throws -> ChapterRevalidation {
        if let failure { throw failure }
        return revalidation
    }
}
