//
//  SourceDescriptor.swift
//  aletheia
//
//  Created by Angelo Carasig on 4/8/2026.
//

import Foundation

struct SourceDescriptor: Sendable, Hashable {
    let slug: String
    let name: String
    let description: String
    let version: String
    let contractVersion: ContractVersion
    let icon: URL?
    let languages: [LanguageCode]
    let baseURL: URL
    let referer: URL
    let pingURL: URL?
    let hosts: [String]
    let rateLimit: RateLimit?
    let contentRating: ContentRating
    let filters: SourceFilters
    let supportedSort: SourceFilter.Sort
    let presets: [SourcePreset]
    let settings: [SourceSetting]
    let quotableSlug: Bool

    var adultOnly: Bool { contentRating == .adult }

    var supportedFilters: [SourceFilter] { filters.all }
}

extension SourceDescriptor {
    static func refererHeaders(_ referer: URL?) -> [String: String] {
        guard let referer, let scheme = referer.scheme, let host = referer.host() else { return [:] }

        var origin = "\(scheme)://\(host)"

        if let port = referer.port, port != (scheme == "https" ? 443 : 80) {
            origin += ":\(port)"
        }

        return ["Referer": referer.absoluteString, "Origin": origin]
    }

    static func declares(_ host: String, in hosts: [String]) -> Bool {
        let host = host.lowercased()
        return hosts.contains { declared in
            let declared = declared.lowercased()
            return host == declared || host.hasSuffix(".\(declared)")
        }
    }

    var fingerprint: String {
        let parts: [String] = [
            slug,
            name,
            baseURL.absoluteString,
            referer.absoluteString,
            languages.map(\.rawValue).sorted().joined(separator: ","),
            supportedFilters.map(\.fingerprint).joined(separator: "|"),
            supportedSort.fingerprint,
            contentRating.rawValue,
        ]

        return Checksum.hex(parts.joined(separator: "\u{1F}"))
    }

    var shortFingerprint: String { String(fingerprint.prefix(Self.shortFingerprintLength)) }

    func identity(list: URL?) -> String {
        guard let list else { return "\(shortFingerprint) · installed manually" }
        return "\(shortFingerprint) · \(list.host() ?? list.absoluteString)"
    }

    var displayedVersion: String {
        #if DEBUG
        if DemoSources.shared != nil { return "" }
        #endif
        return version
    }

    var displayedShortFingerprint: String {
        #if DEBUG
        if DemoSources.shared != nil { return "" }
        #endif
        return shortFingerprint
    }

    func displayedIdentity(list: URL?) -> String {
        #if DEBUG
        if DemoSources.shared != nil { return "" }
        #endif
        return identity(list: list)
    }

    private static let shortFingerprintLength = 12
}

extension SourceDescriptor {
    init(
        manifest: SourceManifest,
        filters: SourceFilters,
        icon: URL?,
        settings values: SourceSettingValues
    ) throws {
        func resolve(_ template: String) -> String {
            var out = template
            for (id, value) in values where !value.isEmpty {
                out = out.replacingOccurrences(of: "${\(id)}", with: value)
            }
            return out
        }

        func url(_ template: String, _ field: String) throws -> URL {
            guard let url = URL(string: resolve(template)), url.scheme != nil else {
                throw PackageError.unresolvedURL(field: field, value: resolve(template))
            }
            return url
        }

        let resolvedBaseURL = try url(manifest.baseURL, "baseURL")

        self.slug = manifest.slug
        #if DEBUG
        let city = DemoSources.shared?.city(for: manifest.slug)
        self.name = city?.name ?? manifest.name
        self.description = city == nil ? manifest.description : ""
        #else
        self.name = manifest.name
        self.description = manifest.description
        #endif
        self.version = manifest.version
        self.contractVersion = manifest.contractVersion
        #if DEBUG
        self.icon = city?.icon ?? icon
        #else
        self.icon = icon
        #endif
        self.languages = manifest.languages
        #if DEBUG
        self.baseURL = city?.baseURL ?? resolvedBaseURL
        #else
        self.baseURL = resolvedBaseURL
        #endif
        self.referer = try url(manifest.referer, "referer")
        self.pingURL = try manifest.pingURL.map { try url($0, "pingURL") }
        self.hosts = manifest.hosts.map(resolve)
        self.rateLimit = manifest.rateLimit
        self.contentRating = manifest.contentRating
        self.filters = filters
        self.supportedSort = manifest.sort
        self.presets = manifest.presets
        self.settings = manifest.settings
        self.quotableSlug = manifest.quotableSlug
    }
}
