//
//  RemoteSource.swift
//  Aletheia
//
//  Created by Angelo Carasig on 5/9/2026.
//

import Foundation

final class RemoteSource: SourceService, AuthenticatingSource, CommentingSource,
    RevalidatingSource, @unchecked Sendable
{
    let descriptor: SourceDescriptor
    let capabilities: Set<SourceCapability>
    let specification: AuthSpecification
    let requester: AuthRequester

    private let package: SourcePackage
    private let engine: ScriptEngine
    private let settings: SourceSettingValues
    private let missing: [SourceSetting]

    var presets: [SourcePreset] { descriptor.presets }
    var missingSettings: [SourceSetting] { missing }

    init(
        package: SourcePackage,
        settings: SourceSettingValues,
        requester: AuthRequester,
        network: NetworkConfiguration,
        log: AppLog = .shared
    ) throws {
        let descriptor = try SourceDescriptor(
            manifest: package.manifest,
            filters: package.filters,
            icon: package.icon,
            settings: settings
        )

        self.package = package
        self.descriptor = descriptor
        self.settings = settings
        self.requester = requester
        var missing = SourceSettingsStore.missing(package.manifest.settings, in: settings)
        #if DEBUG
            if DemoMode.listed("AletheiaDemoMissing").contains(package.manifest.slug) {
                missing.append(
                    .text(id: "demo-key", name: "API Key", placeholder: nil, optional: false))
            }
        #endif
        self.missing = missing

        var capabilities = package.record.capabilities
        if package.auth != nil { capabilities.insert(.authentication) }
        self.capabilities = capabilities

        if let auth = package.auth,
            let challengeURL = URL(string: Self.resolve(auth.challengeURL, with: settings))
        {
            self.specification = AuthSpecification(manifest: auth, challengeURL: challengeURL)
        } else {
            self.specification = AuthSpecification(
                requirements: [],
                challengeURL: descriptor.baseURL,
                userAgent: nil,
                maneuver: "",
                interactive: false
            )
        }

        let bridge = ScriptBridge(
            slug: descriptor.slug,
            hosts: descriptor.hosts,
            headers: descriptor.manifestHeaders(for: .api),
            rateLimit: descriptor.rateLimit,
            network: network,
            log: log
        )
        self.engine = ScriptEngine(
            slug: descriptor.slug, script: package.script, bridge: bridge, log: log)

        if capabilities.contains(.authentication) {
            bridge.route { [requester, weak self] request in
                guard let self else { throw CancellationError() }
                return try await requester.send(request, for: self)
            }
        }
    }

    private static func resolve(_ template: String, with values: SourceSettingValues) -> String {
        var out = template
        for (id, value) in values where !value.isEmpty {
            out = out.replacingOccurrences(of: "${\(id)}", with: value)
        }
        return out
    }

    private func ready() throws {
        guard missing.isEmpty else { throw ScriptError.settingsIncomplete(missing) }
        guard SourceContract.speaks(descriptor.contractVersion) else {
            throw ScriptError.contractUnsupported(descriptor.contractVersion)
        }
    }
}

extension RemoteSource {
    func search(_ query: SearchQuery) async throws -> SearchPage<SeriesStub> {
        try ready()
        return try await engine.call("search", arguments: [query], settings: settings)
    }

    func details(seriesSlug: String) async throws -> SeriesDetail {
        try ready()
        return try await engine.call("details", arguments: [seriesSlug], settings: settings)
    }

    func chapters(seriesSlug: String) async throws -> [ChapterEntry] {
        try ready()
        return try await engine.call("chapters", arguments: [seriesSlug], settings: settings)
    }

    func content(seriesSlug: String, chapterSlug: String) async throws -> [PageURL] {
        try ready()
        return try await engine.call(
            "content", arguments: [seriesSlug, chapterSlug], settings: settings)
    }

    func chapters(seriesSlug: String, stored: Int) async throws -> ChapterRevalidation {
        try ready()
        return try await engine.call(
            "chaptersChanged", arguments: [seriesSlug, stored], settings: settings)
    }

    func comments(
        seriesSlug: String, chapterSlug: String, next: CommentPage.Token?
    ) async throws -> CommentPage {
        try ready()
        return try await engine.call(
            "comments", arguments: [seriesSlug, chapterSlug, Optional(next)], settings: settings)
    }

    func replies(for commentId: String) async throws -> [Comment] {
        guard capabilities.contains(.replies) else { return [] }
        try ready()
        return try await engine.call("replies", arguments: [commentId], settings: settings)
    }

    func pingURL() async -> URL {
        let fallback = descriptor.pingURL ?? descriptor.baseURL
        guard capabilities.contains(.signedPing) else { return fallback }

        let signed: String? = try? await engine.call(
            "pingURL", arguments: [], settings: settings)
        return signed.flatMap(URL.init(string:)) ?? fallback
    }

    func isChallenge(response: HTTPURLResponse, body: Data) async -> Bool {
        guard capabilities.contains(.challengeOverride) else {
            return isCloudflareChallenge(response: response, body: body)
        }

        let verdict: Bool? = try? await engine.call(
            "isChallenge",
            arguments: [
                HostResponse(
                    status: response.statusCode,
                    headers: response.allHeaderFields.reduce(into: [String: String]()) {
                        out, pair in
                        if let key = pair.key as? String, let value = pair.value as? String {
                            out[key] = value
                        }
                    },
                    url: (response.url?.absoluteString ?? ""),
                    text: String(decoding: body, as: UTF8.self)
                ).encodable
            ],
            settings: settings
        )

        return verdict ?? isCloudflareChallenge(response: response, body: body)
    }
}
