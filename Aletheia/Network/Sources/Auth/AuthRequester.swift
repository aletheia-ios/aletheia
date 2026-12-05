//
//  AuthRequester.swift
//  Aletheia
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

        log.log("[\(slug)] credential refresh started", level: .debug, category: .auth)
        return try await refresh(for: source, targeting: url)
    }

    func peek(slug: String) -> SourceCredential? {
        try? Keychain.sources.load(SourceCredential.self, account: slug)
    }

    func flush() async -> [String] {
        let flushed = Keychain.sources.accounts()
        Keychain.sources.deleteAll()
        await SourceWebStore.clear(slugs: flushed)
        lastRefresh.removeAll()
        log.log("flushed \(flushed.count) stored credential(s)", category: .auth)
        return flushed
    }

    func send(_ request: URLRequest, for source: any AuthenticatingSource) async throws -> (
        Data, HTTPURLResponse
    ) {
        var authed = request
        var carriedCredential = false

        if let cached = peek(slug: source.descriptor.slug), cached.isValid() {
            cached.apply(to: &authed)
            carriedCredential = true
        }

        let (data, response) = try await network.send(authed)

        guard await source.isChallenge(response: response, body: data) else {
            return (data, response)
        }

        let slug = source.descriptor.slug
        let signal = source.challengeSignal(response: response, body: data) ?? "source override"
        log.log("[\(slug)] request challenged - \(signal)", category: .auth)

        if let last = lastRefresh[slug], Date().timeIntervalSince(last) < Self.refreshCooldown {
            log.log(
                "[\(slug)] challenge persists after a recent refresh - not capturing again",
                category: .auth)
            return (data, response)
        }

        log.log("[\(slug)] got challenged, refresh + retry", level: .debug, category: .auth)
        let fresh = try await refresh(
            for: source, targeting: request.url, clearingStore: carriedCredential)
        var retry = request
        fresh.apply(to: &retry)
        return try await network.send(retry)
    }

    private func refresh(
        for source: any AuthenticatingSource, targeting url: URL? = nil,
        clearingStore: Bool = false
    ) async throws -> SourceCredential {
        let slug = source.descriptor.slug

        if let existing = refreshTasks[slug] {
            log.log("[\(slug)] joining credential refresh", level: .debug, category: .auth)
            return try await existing.value
        }

        var specification = source.specification.targeting(url)
        specification.slug = slug
        let task = Task<SourceCredential, Error> { [capturer] in
            if clearingStore { await SourceWebStore.clear(slug: slug) }

            return try await capturer.capture(for: specification)
        }
        refreshTasks[slug] = task
        defer {
            refreshTasks[slug] = nil
            lastRefresh[slug] = Date()
        }

        let credential = try await task.value

        try Keychain.sources.save(credential, account: slug)
        log.log("[\(slug)] credential refreshed", category: .auth)

        return credential
    }
}
