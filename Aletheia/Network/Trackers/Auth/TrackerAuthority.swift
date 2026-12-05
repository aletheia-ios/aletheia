//
//  TrackerAuthority.swift
//  Aletheia
//
//  Created by Angelo Carasig on 10/8/2026.
//

import Foundation

actor TrackerAuthority {
    private let network: NetworkConfiguration
    private let services: [Tracker: any TrackerService]
    private let log: AppLog
    private let keychain: KeychainStore

    private var refreshTasks: [Tracker: Task<TrackerCredential, Error>] = [:]

    init(
        network: NetworkConfiguration, services: [Tracker: any TrackerService],
        log: AppLog = .shared, keychain: KeychainStore = Keychain.trackers
    ) {
        self.network = network
        self.services = services
        self.log = log
        self.keychain = keychain
    }

    // MARK: Reading

    nonisolated func peek(_ tracker: Tracker) -> TrackerCredential? {
        try? keychain.load(TrackerCredential.self, account: tracker.rawValue)
    }

    nonisolated func accounts() -> [Tracker: TrackerCredential] {
        Dictionary(
            uniqueKeysWithValues: Tracker.allCases.compactMap { tracker in
                peek(tracker).map { (tracker, $0) }
            })
    }

    func token(for tracker: Tracker) async throws -> String {
        guard let credential = peek(tracker) else { throw TrackerError.signedOut }
        guard !credential.isValid() else { return credential.accessToken }

        guard !credential.needsReauthentication else {
            throw TrackerError.reauthenticationRequired
        }

        return try await refresh(tracker).accessToken
    }

    func recover(_ tracker: Tracker) async throws -> String {
        guard let credential = peek(tracker), credential.isRefreshable else {
            throw TrackerError.reauthenticationRequired
        }
        return try await refresh(tracker).accessToken
    }

    nonisolated func needsReauthentication(_ tracker: Tracker) -> Bool {
        peek(tracker)?.needsReauthentication ?? false
    }

    // MARK: Signing in

    struct Authorization: Sendable {
        let tracker: Tracker
        let url: URL
        let state: String
        let verifier: String
    }

    nonisolated func authorization(for tracker: Tracker) throws -> Authorization {
        guard !tracker.usesPastedToken else { throw TrackerError.signedOut }

        let state = Self.entropy()
        let verifier = Self.entropy()

        var components: URLComponents
        switch tracker {
        case .mangaBaka:
            throw TrackerError.signedOut

        case .anilist:
            guard !Constants.Trackers.anilistClientId.isEmpty else {
                throw TrackerError.notConfigured
            }
            components = URLComponents(
                url: Constants.Trackers.anilistAuthorize, resolvingAgainstBaseURL: false)!
            components.queryItems = [
                .init(name: "client_id", value: Constants.Trackers.anilistClientId),
                .init(name: "response_type", value: "token"),
            ]
            return Authorization(
                tracker: tracker, url: components.url ?? Constants.Trackers.anilistAuthorize,
                state: "", verifier: verifier)

        case .myAnimeList:
            guard !Constants.Trackers.malClientId.isEmpty else { throw TrackerError.notConfigured }
            components = URLComponents(
                url: Constants.Trackers.malAuthorize, resolvingAgainstBaseURL: false)!
            components.queryItems = [
                .init(name: "response_type", value: "code"),
                .init(name: "client_id", value: Constants.Trackers.malClientId),
                .init(name: "redirect_uri", value: Constants.Trackers.malRedirect),
                .init(name: "state", value: state),
                .init(name: "code_challenge", value: verifier),
                .init(name: "code_challenge_method", value: "plain"),
            ]
        }

        guard let url = components.url else { throw TrackerError.unavailable }
        return Authorization(tracker: tracker, url: url, state: state, verifier: verifier)
    }

    func complete(_ callback: URL, with authorization: Authorization) async throws
        -> TrackerCredential
    {
        let tracker = authorization.tracker
        let parameters = Self.parameters(from: callback)

        if let error = parameters["error"] {
            throw TrackerError.rejected(parameters["error_description"] ?? error)
        }

        if !authorization.state.isEmpty {
            guard parameters["state"] == authorization.state else {
                throw TrackerError.rejected("The sign-in response did not match the request.")
            }
        }

        let token: String
        var refreshToken: String?
        var expiresDate: Date?

        switch tracker {
        case .mangaBaka:
            throw TrackerError.signedOut

        case .anilist:
            guard let accessToken = parameters["access_token"] else {
                throw TrackerError.rejected("No token was returned.")
            }
            token = accessToken
            expiresDate =
                parameters["expires_in"]
                .flatMap(TimeInterval.init)
                .map { Date().addingTimeInterval($0) }
                ?? TrackerCredential.expiry(inJWT: accessToken)

        case .myAnimeList:
            guard let code = parameters["code"] else {
                throw TrackerError.rejected("No authorization code was returned.")
            }
            let response = try await exchange(
                fields: [
                    "client_id": Constants.Trackers.malClientId,
                    "code": code,
                    "code_verifier": authorization.verifier,
                    "grant_type": "authorization_code",
                    "redirect_uri": Constants.Trackers.malRedirect,
                ]
            )
            token = response.accessToken
            refreshToken = response.refreshToken
            expiresDate = response.expiresDate
        }

        guard let service = services[tracker] else { throw TrackerError.unavailable }
        let viewer = try await service.viewer(token: token)

        let credential = TrackerCredential(
            accessToken: token,
            refreshToken: refreshToken,
            expiresDate: expiresDate,
            username: viewer.name,
            avatar: viewer.avatar,
            scoreFormat: tracker.fixedScoreFormat ?? viewer.scoreFormat,
            stats: viewer.stats
        )

        try store(credential, for: tracker)
        log.log("[\(tracker.rawValue)] signed in", category: .trackers)
        return credential
    }

    func signIn(token pasted: String, for tracker: Tracker) async throws -> TrackerCredential {
        let token = pasted.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !token.isEmpty else { throw TrackerError.rejected("Paste your token to continue.") }
        guard let service = services[tracker] else { throw TrackerError.unavailable }

        let viewer = try await service.viewer(token: token)

        let credential = TrackerCredential(
            accessToken: token,
            refreshToken: nil,
            expiresDate: nil,
            username: viewer.name,
            avatar: viewer.avatar,
            scoreFormat: tracker.fixedScoreFormat ?? viewer.scoreFormat,
            stats: viewer.stats
        )

        try store(credential, for: tracker)
        log.log("[\(tracker.rawValue)] signed in", category: .trackers)
        return credential
    }

    func refreshProfile(_ tracker: Tracker) async throws -> TrackerCredential {
        guard let service = services[tracker] else { throw TrackerError.unavailable }
        let viewer = try await service.viewer(token: token(for: tracker))
        guard var credential = peek(tracker) else { throw TrackerError.signedOut }

        credential.username = viewer.name
        credential.avatar = viewer.avatar
        credential.scoreFormat = tracker.fixedScoreFormat ?? viewer.scoreFormat
        credential.stats = viewer.stats

        try store(credential, for: tracker)
        return credential
    }

    func signOut(_ tracker: Tracker) {
        refreshTasks[tracker]?.cancel()
        refreshTasks[tracker] = nil
        keychain.delete(account: tracker.rawValue)
        log.log("[\(tracker.rawValue)] signed out", category: .trackers)
    }

    // MARK: Refresh

    private func refresh(_ tracker: Tracker) async throws -> TrackerCredential {
        if let existing = refreshTasks[tracker] {
            log.log(
                "[\(tracker.rawValue)] refresh already running, waiting on it",
                level: .debug, category: .trackers)
            return try await existing.value
        }

        guard let credential = peek(tracker), let refreshToken = credential.refreshToken else {
            throw TrackerError.reauthenticationRequired
        }

        let task = Task<TrackerCredential, Error> { [weak self] in
            guard let self else { throw TrackerError.unavailable }
            return try await self.perform(refresh: refreshToken, for: tracker, on: credential)
        }
        refreshTasks[tracker] = task
        defer { refreshTasks[tracker] = nil }

        return try await task.value
    }

    private func perform(
        refresh refreshToken: String,
        for tracker: Tracker,
        on credential: TrackerCredential
    ) async throws -> TrackerCredential {
        guard tracker == .myAnimeList else { throw TrackerError.reauthenticationRequired }

        let response: TokenResponse
        do {
            response = try await exchange(
                fields: [
                    "client_id": Constants.Trackers.malClientId,
                    "grant_type": "refresh_token",
                    "refresh_token": refreshToken,
                ]
            )
        } catch TrackerError.reauthenticationRequired {
            var stranded = credential
            stranded.refreshToken = nil
            stranded.expiresDate = .distantPast
            try store(stranded, for: tracker)
            throw TrackerError.reauthenticationRequired
        }

        var updated = credential
        updated.accessToken = response.accessToken
        updated.refreshToken = response.refreshToken ?? refreshToken
        updated.expiresDate = response.expiresDate
        updated.issuedDate = .now

        try store(updated, for: tracker)
        log.log("[\(tracker.rawValue)] token refreshed", category: .trackers)
        return updated
    }

    private func store(_ credential: TrackerCredential, for tracker: Tracker) throws {
        try keychain.save(credential, account: tracker.rawValue)
    }

    // MARK: Token endpoint

    private struct TokenResponse: Sendable {
        let accessToken: String
        let refreshToken: String?
        let expiresDate: Date?
    }

    private struct TokenPayload: Decodable {
        let access_token: String
        let refresh_token: String?
        let expires_in: TimeInterval?
    }

    private func exchange(fields: [String: String]) async throws -> TokenResponse {
        #if DEBUG
            if DemoStore.shared != nil { throw TrackerError.unavailable }
        #endif
        var request = URLRequest(url: Constants.Trackers.malToken)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.setValue(Constants.Trackers.userAgent, forHTTPHeaderField: "User-Agent")
        request.httpBody = Self.form(fields).data(using: .utf8)

        let (data, response) = try await network.send(request)

        guard (200...299).contains(response.statusCode) else {
            if response.statusCode == 401 || response.statusCode == 400 {
                throw TrackerError.reauthenticationRequired
            }
            throw TrackerError.rejected("Couldn't sign in (\(response.statusCode)).")
        }

        guard let payload = try? JSONDecoder().decode(TokenPayload.self, from: data) else {
            throw TrackerError.rejected("The sign-in response could not be read.")
        }

        return TokenResponse(
            accessToken: payload.access_token,
            refreshToken: payload.refresh_token,
            expiresDate: payload.expires_in.map { Date().addingTimeInterval($0) }
                ?? TrackerCredential.expiry(inJWT: payload.access_token)
        )
    }

    // MARK: Helpers

    private static func form(_ fields: [String: String]) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")

        return
            fields
            .map { key, value in
                let encoded = value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
                return "\(key)=\(encoded)"
            }
            .joined(separator: "&")
    }

    private static func parameters(from url: URL) -> [String: String] {
        var found: [String: String] = [:]

        func absorb(_ query: String?) {
            guard let query else { return }
            var components = URLComponents()
            components.percentEncodedQuery = query
            for item in components.queryItems ?? [] where item.value != nil {
                found[item.name] = item.value
            }
        }

        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        absorb(components?.percentEncodedQuery)
        absorb(components?.percentEncodedFragment)
        return found
    }

    private static func entropy() -> String {
        let raw = UUID().uuidString + UUID().uuidString
        return raw.replacingOccurrences(of: "-", with: "")
    }
}
