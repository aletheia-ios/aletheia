//
//  AuthRequester.swift
//  aletheia
//
//  Created by Angelo Carasig on 4/8/2026.
//

import Foundation

actor AuthRequester {
    private let network: NetworkConfiguration
    private let capturer: any AuthCapturing
    private let log: AppLog
    private var refreshTasks: [String: Task<SourceCredential, Error>] = [:]
    private var lastRefresh: [String: Date] = [:]

    private static let refreshCooldown: TimeInterval = 30

    init(network: NetworkConfiguration, capturer: any AuthCapturing, log: AppLog) {
        self.network = network
        self.capturer = capturer
        self.log = log
    }

    func credential(for source: any AuthenticatingSource, targeting url: URL? = nil) async throws
        -> SourceCredential
    {
        let slug = source.descriptor.slug

        if let cached = try? Keychain.sources.load(SourceCredential.self, account: slug),
            cached.isValid()
        {
            return cached
        }

        log.log("[\(slug)] no cached cred, refreshing", category: "auth")
        return try await refresh(for: source, targeting: url)
    }

    func forceRefresh(for source: any AuthenticatingSource) async throws -> SourceCredential {
        try await refresh(for: source)
    }

    func peek(slug: String) -> SourceCredential? {
        try? Keychain.sources.load(SourceCredential.self, account: slug)
    }

    func send(_ request: URLRequest, for source: any AuthenticatingSource) async throws -> (
        Data, HTTPURLResponse
    ) {
        var authed = request

        if let cached = peek(slug: source.descriptor.slug), cached.isValid() {
            cached.apply(to: &authed)
        }

        let (data, response) = try await network.send(authed)

        guard await source.isChallenge(response: response, body: data) else {
            return (data, response)
        }

        let slug = source.descriptor.slug
        log.log(
            "[\(slug)] challenged \(request.url?.path() ?? "/") - sent \(describe(authed))",
            category: "auth")

        if let last = lastRefresh[slug], Date().timeIntervalSince(last) < Self.refreshCooldown {
            log.log(
                "[\(slug)] challenge persists after a recent refresh - not capturing again",
                category: "auth")
            return (data, response)
        }

        log.log("[\(slug)] got challenged, refresh + retry", category: "auth")
        let fresh = try await refresh(for: source, targeting: request.url)
        var retry = request
        fresh.apply(to: &retry)
        return try await network.send(retry)
    }

    private func describe(_ request: URLRequest) -> String {
        let headers = request.allHTTPHeaderFields ?? [:]
        let cookies = (headers["Cookie"] ?? "")
            .split(separator: ";")
            .compactMap { $0.split(separator: "=").first?.trimmingCharacters(in: .whitespaces) }
            .sorted()
        let ambient = request.url.flatMap { HTTPCookieStorage.shared.cookies(for: $0) } ?? []

        return "headers [\(headers.keys.sorted().joined(separator: ", "))]"
            + ", cookie [\(cookies.joined(separator: ", "))]"
            + ", shared jar [\(ambient.map(\.name).sorted().joined(separator: ", "))]"
    }

    private func refresh(for source: any AuthenticatingSource, targeting url: URL? = nil)
        async throws -> SourceCredential
    {
        let slug = source.descriptor.slug

        if let existing = refreshTasks[slug] {
            log.log("[\(slug)] refresh already running, waiting on it", category: "auth")
            return try await existing.value
        }

        let specification = source.specification.targeting(url)
        let task = Task<SourceCredential, Error> { [capturer] in
            try await capturer.capture(for: specification)
        }
        refreshTasks[slug] = task
        defer {
            refreshTasks[slug] = nil
            lastRefresh[slug] = Date()
        }

        let credential = try await task.value

        do {
            try Keychain.sources.save(credential, account: slug)
            log.log("[\(slug)] credential saved to keychain", category: "auth")
        } catch {
            log.log("[\(slug)] keychain save FAILED - \(error)", level: .error, category: "auth")
            throw error
        }

        return credential
    }
}
