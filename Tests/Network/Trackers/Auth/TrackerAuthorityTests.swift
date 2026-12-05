//
//  TrackerAuthorityTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Testing

@testable import Aletheia

@Suite("TrackerAuthority")
struct TrackerAuthorityTests {

    private struct Refusing: TrackerService {
        let tracker: Tracker = .mangaBaka

        func viewer(token: String) async throws -> TrackerViewer {
            throw TrackerError.reauthenticationRequired
        }

        func search(_ query: String, adult: Bool, token: String) async throws -> [TrackerCandidate]
        {
            []
        }

        func entry(remoteId: Int64, token: String) async throws -> TrackerEntry {
            throw TrackerError.notFound
        }

        func save(_ update: TrackerUpdate, token: String) async throws -> TrackerEntry {
            throw TrackerError.notFound
        }

        func delete(_ entry: TrackerEntry, token: String) async throws {}
    }

    private func authority(
        _ services: [Tracker: any TrackerService] = [:], network: RouteNetwork = RouteNetwork(),
        keychain: KeychainStore = KeychainStore(service: "moe.aletheia.tests.\(UUID())")
    ) -> TrackerAuthority {
        TrackerAuthority(network: network, services: services, keychain: keychain)
    }

    private func keychain(_ credential: TrackerCredential, for tracker: Tracker) throws
        -> KeychainStore
    {
        let store = KeychainStore(service: "moe.aletheia.tests.\(UUID())")
        try store.save(credential, account: tracker.rawValue)
        return store
    }

    private func credential(
        _ token: String = "a", refresh: String? = nil, expires: Date? = nil
    ) -> TrackerCredential {
        TrackerCredential(
            accessToken: token, refreshToken: refresh, expiresDate: expires, username: "reader",
            scoreFormat: .point10)
    }

    private func authorization(_ tracker: Tracker, state: String = "")
        -> TrackerAuthority.Authorization
    {
        TrackerAuthority.Authorization(
            tracker: tracker, url: URL(string: "https://example.test")!, state: state, verifier: "v"
        )
    }

    @Test
    func pastedTokenAuthorization() {
        #expect(throws: TrackerError.signedOut) {
            _ = try authority().authorization(for: .mangaBaka)
        }
    }

    @Test
    func callbackError() async {
        let callback = URL(
            string: "aletheia://auth?error=access_denied&error_description=Denied%20by%20user")!

        await #expect(throws: TrackerError.rejected("Denied by user")) {
            _ = try await authority().complete(
                callback, with: authorization(.myAnimeList, state: "s"))
        }
    }

    @Test
    func stateMismatch() async {
        let callback = URL(string: "aletheia://auth?code=c&state=other")!

        await #expect(
            throws: TrackerError.rejected("The sign-in response did not match the request.")
        ) {
            _ = try await authority().complete(
                callback, with: authorization(.myAnimeList, state: "s"))
        }
    }

    @Test
    func missingCode() async {
        let callback = URL(string: "aletheia://auth?state=s")!

        await #expect(throws: TrackerError.rejected("No authorization code was returned.")) {
            _ = try await authority().complete(
                callback, with: authorization(.myAnimeList, state: "s"))
        }
    }

    @Test
    func missingToken() async {
        let callback = URL(string: "aletheia://auth#token_type=Bearer")!

        await #expect(throws: TrackerError.rejected("No token was returned.")) {
            _ = try await authority().complete(callback, with: authorization(.anilist))
        }
    }

    @Test
    func fragmentError() async {
        let callback = URL(string: "aletheia://auth#error=server_error")!

        await #expect(throws: TrackerError.rejected("server_error")) {
            _ = try await authority().complete(callback, with: authorization(.anilist))
        }
    }

    @Test
    func blankToken() async {
        await #expect(throws: TrackerError.rejected("Paste your token to continue.")) {
            _ = try await authority().signIn(token: " \n ", for: .mangaBaka)
        }
    }

    @Test
    func noService() async {
        await #expect(throws: TrackerError.unavailable) {
            _ = try await authority().signIn(token: "k", for: .mangaBaka)
        }
    }

    @Test
    func refusedToken() async {
        await #expect(throws: TrackerError.reauthenticationRequired) {
            _ = try await authority([.mangaBaka: Refusing()]).signIn(token: "k", for: .mangaBaka)
        }
    }

    @Test
    func accounts() throws {
        let store = try keychain(credential(), for: .anilist)
        defer { store.deleteAll() }

        let accounts = authority(keychain: store).accounts()

        #expect(accounts.mapValues(\.accessToken) == [.anilist: "a"])
    }

    @Test
    func validToken() async throws {
        let network = RouteNetwork()
        let store = try keychain(credential(expires: .now.addingTimeInterval(3600)), for: .anilist)
        defer { store.deleteAll() }

        let token = try await authority(network: network, keychain: store).token(for: .anilist)

        #expect(token == "a")
        #expect(network.requests.isEmpty)
    }

    @Test
    func signedOutToken() async {
        await #expect(throws: TrackerError.signedOut) {
            _ = try await authority().token(for: .anilist)
        }
    }

    @Test
    func expiredToken() async throws {
        let network = RouteNetwork()
        let store = try keychain(credential(expires: .distantPast), for: .anilist)
        defer { store.deleteAll() }
        let subject = authority(network: network, keychain: store)

        await #expect(throws: TrackerError.reauthenticationRequired) {
            _ = try await subject.token(for: .anilist)
        }

        #expect(subject.needsReauthentication(.anilist))
        #expect(network.requests.isEmpty)
    }

    @Test
    func refreshToken() async throws {
        let network = RouteNetwork()
        network.serve(
            "POST", "/v1/oauth2/token",
            json: #"{"access_token":"new","refresh_token":"r2","expires_in":3600}"#)
        let store = try keychain(credential(refresh: "r", expires: .distantPast), for: .myAnimeList)
        defer { store.deleteAll() }
        let subject = authority(network: network, keychain: store)

        let token = try await subject.token(for: .myAnimeList)

        let fields = try #require(network.requests("POST", "/v1/oauth2/token").first).formFields
        #expect(fields["grant_type"] == "refresh_token")
        #expect(fields["refresh_token"] == "r")

        let stored = try #require(subject.peek(.myAnimeList))
        #expect(token == "new")
        #expect(stored.accessToken == "new")
        #expect(stored.refreshToken == "r2")
        #expect(stored.isValid())
    }

    @Test
    func refusedRefresh() async throws {
        let network = RouteNetwork()
        network.serve("POST", "/v1/oauth2/token", status: 400, json: "{}")
        let store = try keychain(credential(refresh: "r", expires: .distantPast), for: .myAnimeList)
        defer { store.deleteAll() }
        let subject = authority(network: network, keychain: store)

        await #expect(throws: TrackerError.reauthenticationRequired) {
            _ = try await subject.token(for: .myAnimeList)
        }

        #expect(subject.peek(.myAnimeList)?.refreshToken == nil)
        #expect(subject.needsReauthentication(.myAnimeList))
    }

    @Test
    func recoverWithoutRefresh() async throws {
        let store = try keychain(credential(), for: .anilist)
        defer { store.deleteAll() }

        await #expect(throws: TrackerError.reauthenticationRequired) {
            _ = try await authority(keychain: store).recover(.anilist)
        }
    }

    @Test
    func signOut() async throws {
        let store = try keychain(credential(), for: .anilist)
        defer { store.deleteAll() }
        let subject = authority(keychain: store)

        await subject.signOut(.anilist)

        #expect(subject.peek(.anilist) == nil)
        #expect(subject.accounts().isEmpty)
    }

    @Test
    func pastedToken() async throws {
        let network = RouteNetwork()
        network.serve(
            "GET", "/v1/my/profile",
            json: #"{"status":200,"data":{"preferred_username":"reader","rating_steps":10}}"#)
        let store = KeychainStore(service: "moe.aletheia.tests.\(UUID())")
        defer { store.deleteAll() }
        let subject = authority(
            [.mangaBaka: MangaBakaService(network: network)], network: network, keychain: store)

        let credential = try await subject.signIn(token: " k \n", for: .mangaBaka)

        #expect(credential.accessToken == "k")
        #expect(credential.expiresDate == nil)
        #expect(subject.peek(.mangaBaka) == credential)
    }

    @Test
    func completeExchange() async throws {
        let network = RouteNetwork()
        network.serve(
            "POST", "/v1/oauth2/token",
            json: #"{"access_token":"a","refresh_token":"r","expires_in":3600}"#)
        network.serve("GET", "/v2/users/@me", json: #"{"name":"reader"}"#)
        let store = KeychainStore(service: "moe.aletheia.tests.\(UUID())")
        defer { store.deleteAll() }
        let subject = authority(
            [.myAnimeList: MyAnimeListService(network: network)], network: network, keychain: store)
        let callback = URL(string: "aletheia://auth?code=c&state=s")!

        let credential = try await subject.complete(
            callback, with: authorization(.myAnimeList, state: "s"))

        let fields = try #require(network.requests("POST", "/v1/oauth2/token").first).formFields
        #expect(fields["grant_type"] == "authorization_code")
        #expect(fields["code"] == "c")
        #expect(fields["code_verifier"] == "v")

        #expect(credential.username == "reader")
        #expect(credential.refreshToken == "r")
        #expect(subject.peek(.myAnimeList) == credential)
    }
}
