//
//  SourceManifest.swift
//  Aletheia
//
//  Created by Angelo Carasig on 5/9/2026.
//

import Foundation

struct SourceManifest: Codable, Sendable, Hashable {
    let slug: String
    let name: String
    let description: String
    let version: String
    let minAppVersion: String
    let contractVersion: ContractVersion
    let languages: [LanguageCode]
    let baseURL: String
    let referer: String?
    let pingURL: String?
    let hosts: [String]
    let rateLimit: RateLimit?
    let contentRating: ContentRating
    let sort: SourceFilter.Sort
    let presets: [SourcePreset]
    let settings: [SourceSetting]
    let quotableSlug: Bool
    let headers: SourceHeaderScopes

    let replaces: [String]

    private enum CodingKeys: String, CodingKey {
        case slug, name, description, version, minAppVersion, contractVersion
        case languages, baseURL, referer, pingURL, hosts, rateLimit, contentRating
        case sort, presets, settings, quotableSlug, replaces, headers
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        slug = try Self.validated(container.decode(String.self, forKey: .slug))
        name = try container.decode(String.self, forKey: .name)
        description = try container.decode(String.self, forKey: .description)
        version = try container.decode(String.self, forKey: .version)
        minAppVersion = try container.decode(String.self, forKey: .minAppVersion)
        contractVersion = try container.decode(ContractVersion.self, forKey: .contractVersion)
        languages = try container.decode([LanguageCode].self, forKey: .languages)
        baseURL = try container.decode(String.self, forKey: .baseURL)
        referer = try container.decodeIfPresent(String.self, forKey: .referer)
        pingURL = try container.decodeIfPresent(String.self, forKey: .pingURL)
        hosts = try Self.validated(hosts: container.decode([String].self, forKey: .hosts))
        rateLimit = try container.decodeIfPresent(RateLimit.self, forKey: .rateLimit)
        contentRating = try container.decode(ContentRating.self, forKey: .contentRating)
        sort = try container.decode(SourceFilter.Sort.self, forKey: .sort)
        presets = try container.decodeIfPresent([SourcePreset].self, forKey: .presets) ?? []
        settings = try container.decodeIfPresent([SourceSetting].self, forKey: .settings) ?? []
        quotableSlug = try container.decodeIfPresent(Bool.self, forKey: .quotableSlug) ?? false
        let declared = try container.decodeIfPresent([String].self, forKey: .replaces) ?? []
        #if DEBUG
            replaces = declared + DemoMode.listed("AletheiaDemoReplaces").sorted()
        #else
            replaces = declared
        #endif
        headers =
            try container.decodeIfPresent(SourceHeaderScopes.self, forKey: .headers)
            ?? SourceHeaderScopes()
    }
}

struct SourceHeaderScopes: Codable, Sendable, Hashable {
    var all: [String: String] = [:]
    var api: [String: String] = [:]
    var pages: [String: String] = [:]
    var covers: [String: String] = [:]
    var ping: [String: String] = [:]

    private enum CodingKeys: String, CodingKey {
        case all, api, pages, covers, ping
    }

    init(
        all: [String: String] = [:], api: [String: String] = [:], pages: [String: String] = [:],
        covers: [String: String] = [:], ping: [String: String] = [:]
    ) {
        self.all = all
        self.api = api
        self.pages = pages
        self.covers = covers
        self.ping = ping
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        self.init(
            all: try container.decodeIfPresent([String: String].self, forKey: .all) ?? [:],
            api: try container.decodeIfPresent([String: String].self, forKey: .api) ?? [:],
            pages: try container.decodeIfPresent([String: String].self, forKey: .pages) ?? [:],
            covers: try container.decodeIfPresent([String: String].self, forKey: .covers) ?? [:],
            ping: try container.decodeIfPresent([String: String].self, forKey: .ping) ?? [:]
        )
    }
}

extension SourceManifest {

    private static let shape = /^[a-z0-9]+(-[a-z0-9]+)*(\.[a-z0-9]+(-[a-z0-9]+)*)+$/

    static func validated(_ slug: String) throws -> String {
        guard slug.count <= 128, slug.wholeMatch(of: shape) != nil else {
            throw PackageError.badSlug(slug)
        }
        return slug
    }

    enum Takeover: Hashable, Sendable {
        case sameNamespace(String)

        case needsConfirmation(String)

        case refused(String)

        var slug: String {
            switch self {
            case .sameNamespace(let slug), .needsConfirmation(let slug), .refused(let slug): slug
            }
        }
    }

    private static let replaceable = /^[a-z0-9]+([-.][a-z0-9]+)*$/

    static func isReplaceable(_ slug: String) -> Bool {
        slug.count <= 128 && slug.wholeMatch(of: replaceable) != nil
    }

    func takeover(of slug: String) -> Takeover {
        let namespace = { (value: String) in value.split(separator: ".").prefix(2) }

        guard Self.isReplaceable(slug) else { return .refused(slug) }
        guard slug.contains(".") else { return .needsConfirmation(slug) }
        guard namespace(slug) == namespace(self.slug) else { return .refused(slug) }
        return .sameNamespace(slug)
    }

    var takeovers: [Takeover] {
        replaces.filter { $0 != slug }.map(takeover(of:))
    }

    static func validated(hosts: [String]) throws -> [String] {
        for host in hosts where !host.contains("${") {
            guard host.split(separator: ".").count >= 2 else {
                throw PackageError.badHost(host)
            }
        }
        return hosts
    }
}

enum ContentRating: String, Codable, Sendable, Hashable {
    case mixed
    case adult
}

struct RateLimit: Codable, Sendable, Hashable {
    let requests: Int
    let per: TimeInterval
}
