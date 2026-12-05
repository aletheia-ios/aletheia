//
//  SourceService.swift
//  Aletheia
//
//  Created by Angelo Carasig on 4/8/2026.
//

import Foundation

protocol SourceService: Sendable {
    var descriptor: SourceDescriptor { get }

    var presets: [SourcePreset] { get }

    var capabilities: Set<SourceCapability> { get }

    var missingSettings: [SourceSetting] { get }

    func search(_ query: SearchQuery) async throws -> SearchPage<SeriesStub>

    func details(seriesSlug: String) async throws -> SeriesDetail

    func chapters(seriesSlug: String) async throws -> [ChapterEntry]

    func content(seriesSlug: String, chapterSlug: String) async throws -> [PageURL]

    func pingURL() async -> URL
}

extension SourceService {
    var presets: [SourcePreset] { [] }

    var missingSettings: [SourceSetting] { [] }

    var requestHeaders: [String: String] {
        withLogin(descriptor.headers(for: .pages), sharingSession: true)
    }

    func coverHeaders(for url: URL) -> [String: String] {
        let declared =
            url.host().map { SourceDescriptor.declares($0, in: descriptor.hosts) } ?? false

        return withLogin(descriptor.headers(for: .covers), sharingSession: declared)
    }

    private func withLogin(_ base: [String: String], sharingSession: Bool) -> [String: String] {
        let credential: SourceCredential? =
            if capabilities.contains(.authentication),
                let source = self as? any AuthenticatingSource
            {
                try? Keychain.sources.load(SourceCredential.self, account: source.descriptor.slug)
            } else {
                nil
            }

        return SourceDescriptor.layered(base, over: credential, sharingSession: sharingSession)
    }

    func resolvedSort(for query: SearchQuery) -> SortSelection {
        query.sort ?? descriptor.supportedSort.defaultSelection
    }

    func allowsAdult(for query: SearchQuery) -> Bool {
        guard !descriptor.adultOnly else { return true }

        let chosen = query.filters.flatMap { selection -> [(filter: String, option: String)] in
            switch selection {
            case .select(let id, let optionID):
                return [(id, optionID)]
            case .multiSelect(let id, let included, _):
                return included.map { (id, $0) }
            case .text, .number:
                return []
            }
        }

        return chosen.contains { pair in
            descriptor.supportedFilters.contains { filter in
                switch filter {
                case .select(let id, _, let options), .multiSelect(let id, _, let options, _):
                    id == pair.filter
                        && options.contains {
                            $0.id == pair.option && $0.sensitivity == .adult
                        }
                case .text, .number:
                    false
                }
            }
        }
    }
}

typealias Source = any SourceService
