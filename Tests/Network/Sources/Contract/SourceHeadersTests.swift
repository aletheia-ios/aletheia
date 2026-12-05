//
//  SourceHeadersTests.swift
//  Tests
//
//  Created by Angelo Carasig on 5/11/2026.
//

import Foundation
import GRDB
import Kingfisher
import Tagged
import Testing

@testable import Aletheia

@Suite("SourceHeaders")
struct SourceHeadersTests {
    private let cover = URL(string: "https://cdn.other.test/c.jpg")!

    private func descriptor(
        referer: String? = nil, headers: [String: Any] = [:], settings: SourceSettingValues = [:]
    ) throws -> SourceDescriptor {
        var object: [String: Any] = [
            "slug": "moe.test.source", "name": "Test", "description": "", "version": "1.0.0",
            "minAppVersion": "1.0", "contractVersion": "1.0", "languages": ["en"],
            "baseURL": "https://base.test", "hosts": ["example.test"], "contentRating": "mixed",
            "sort": ["options": [], "default": "latest"], "headers": headers,
        ]
        object["referer"] = referer

        let data = try JSONSerialization.data(withJSONObject: object)
        let manifest = try JSONDecoder().decode(SourceManifest.self, from: data)

        return try SourceDescriptor(
            manifest: manifest, filters: SourceFilters([]), icon: nil, settings: settings)
    }

    @Test
    func defaultAgent() throws {
        let headers = try descriptor().headers(for: .pages)

        #expect(headers == ["User-Agent": Constants.Network.userAgent])
    }

    @Test(arguments: [
        SourceDescriptor.HeaderKind.api, .pages, .covers, .ping,
    ])
    func kindBeatsAll(kind: SourceDescriptor.HeaderKind) throws {
        let scoped: [String: Any] = [
            "all": ["User-Agent": "All/1", "X-All": "1"],
            String(describing: kind): ["user-agent": "Kind/1"],
        ]

        let headers = try descriptor(headers: scoped).headers(for: kind)

        #expect(headers == ["user-agent": "Kind/1", "X-All": "1"])
    }

    @Test
    func manifestBeatsDefault() throws {
        let headers = try descriptor(headers: ["all": ["User-Agent": "Aletheia/1.0"]])
            .headers(for: .pages)

        #expect(headers == ["User-Agent": "Aletheia/1.0"])
    }

    @Test
    func kindsStayApart() throws {
        let headers = try descriptor(headers: ["covers": ["X-Cover": "1"]]).headers(for: .pages)

        #expect(headers["X-Cover"] == nil)
    }

    @Test
    func placeholderResolved() throws {
        let headers = try descriptor(
            headers: ["pages": ["Referer": "${server}/app"]],
            settings: ["server": "https://komga.test"]
        ).headers(for: .pages)

        #expect(headers["Referer"] == "https://komga.test/app")
    }

    @Test
    func placeholderDropped() throws {
        let headers = try descriptor(
            headers: ["pages": ["Referer": "${server}/app", "X-Keep": "1"]]
        ).headers(for: .pages)

        #expect(headers["Referer"] == nil)
        #expect(headers["X-Keep"] == "1")
    }

    @Test
    func internalReferer() throws {
        let covers = ["covers": ["Referer": "https://covers.test"]]
        let pages = ["pages": ["Referer": "https://pages.test"]]

        let all = try descriptor(
            referer: "https://legacy.test", headers: covers.merging(pages) { $1 })
        let withoutCovers = try descriptor(referer: "https://legacy.test", headers: pages)
        let legacyOnly = try descriptor(referer: "https://legacy.test")
        let none = try descriptor()

        #expect(all.referer.absoluteString == "https://covers.test")
        #expect(withoutCovers.referer.absoluteString == "https://pages.test")
        #expect(legacyOnly.referer.absoluteString == "https://legacy.test")
        #expect(none.referer.absoluteString == "https://base.test")
    }

    @Test
    func legacyFallback() throws {
        let headers = try descriptor(referer: "https://legacy.test/x").headers(for: .pages)

        #expect(headers["Referer"] == "https://legacy.test/x")
        #expect(headers["Origin"] == "https://legacy.test")
    }

    @Test
    func legacyFallbackPerKind() throws {
        let source = try descriptor(
            referer: "https://legacy.test", headers: ["pages": ["Referer": "https://pages.test"]])

        let pages = source.headers(for: .pages)
        let covers = source.headers(for: .covers)

        #expect(pages["Referer"] == "https://pages.test")
        #expect(pages["Origin"] == nil)
        #expect(covers["Origin"] == "https://legacy.test")
    }

    @Test
    func loginBeatsManifest() {
        let credential = SourceCredential(
            cookies: ["cf": "1"], headers: ["X-Csrf": "t"], userAgent: "Captured/2", expiresAt: nil)
        let manifest = ["User-Agent": "Aletheia/1.0", "cookie": "stale=1"]

        let headers = SourceDescriptor.layered(manifest, over: credential, sharingSession: true)

        #expect(headers == ["User-Agent": "Captured/2", "X-Csrf": "t", "Cookie": "cf=1"])
    }

    @Test
    func loginCookieStaysHome() {
        let credential = SourceCredential(
            cookies: ["cf": "1"], headers: ["X-Csrf": "t"], userAgent: "Captured/2", expiresAt: nil)

        let headers = SourceDescriptor.layered(
            ["User-Agent": "Aletheia/1.0", "X-Extra": "1"], over: credential, sharingSession: false)

        #expect(headers == ["User-Agent": "Captured/2", "X-Extra": "1"])
    }

    @Test
    func undeclaredCoverHost() {
        let source = FakeSource(
            headers: SourceHeaderScopes(
                all: ["User-Agent": "Aletheia/1.0"], pages: ["X-Page": "1"],
                covers: ["X-Cover": "1"]))

        let headers = source.coverHeaders(for: cover)

        #expect(headers["User-Agent"] == "Aletheia/1.0")
        #expect(headers["X-Cover"] == "1")
        #expect(headers["X-Page"] == nil)
    }

    @Test
    func installedCovers() throws {
        let client = try DatabaseClient(inMemory: ())
        let source = FakeSource(
            headers: SourceHeaderScopes(
                all: ["User-Agent": "Aletheia/1.0"], pages: ["X-Page": "1"],
                covers: ["X-Cover": "1"]))
        let registry = Compositor.Registry(sources: [source], database: client)

        let headers = SourceHeaders.for(
            slug: source.descriptor.slug, kind: .covers, url: cover, registry: registry)

        #expect(headers["User-Agent"] == "Aletheia/1.0")
        #expect(headers["X-Cover"] == "1")
        #expect(headers["X-Page"] == nil)
    }

    @Test
    func hostFallback() throws {
        let client = try DatabaseClient(inMemory: ())
        let source = FakeSource(
            hosts: ["other.test"], headers: SourceHeaderScopes(covers: ["X-Cover": "1"]))
        let registry = Compositor.Registry(sources: [source], database: client)

        let headers = SourceHeaders.for(slug: nil, kind: .covers, url: cover, registry: registry)

        #expect(headers["X-Cover"] == "1")
    }

    @Test
    func sourceIDResolves() async throws {
        let client = try DatabaseClient(inMemory: ())
        let record = try await client.writer.write { db in try Seed.source("moe.test.one", in: db) }
        let id = try #require(record.id).rawValue
        let one = FakeSource(
            slug: "moe.test.one", hosts: ["other.test"],
            headers: SourceHeaderScopes(covers: ["X-One": "1"]))
        let two = FakeSource(
            slug: "moe.test.two", hosts: ["other.test"],
            headers: SourceHeaderScopes(covers: ["X-Two": "1"]))
        let registry = Compositor.Registry(sources: [one, two], database: client)

        registry.replace([one, two])
        let slug = registry.slug(forSourceID: id)
        let request = try #require(
            AnyModifier.cover(slug: nil, sourceID: id, registry: registry)
                .modified(for: URLRequest(url: cover)))

        #expect(slug == "moe.test.one")
        #expect(request.value(forHTTPHeaderField: "X-One") == "1")
        #expect(request.value(forHTTPHeaderField: "X-Two") == nil)
    }

    @Test
    func ambiguousHost() throws {
        let client = try DatabaseClient(inMemory: ())
        let published = FakeSource(
            slug: "moe.test.one", hosts: ["other.test"],
            headers: SourceHeaderScopes(covers: ["X-One": "1"]))
        let dev = FakeSource(
            slug: "moe.test.two", hosts: ["other.test"],
            headers: SourceHeaderScopes(covers: ["X-Two": "1"]))
        let registry = Compositor.Registry(sources: [published, dev], database: client)
        let referer = try #require(URL(string: "https://legacy.test/x"))

        let headers = SourceHeaders.for(
            slug: nil, kind: .covers, url: cover, registry: registry, referer: referer)

        #expect(headers == ["Referer": "https://legacy.test/x", "Origin": "https://legacy.test"])
    }

    @Test
    func uninstalledFallback() throws {
        let client = try DatabaseClient(inMemory: ())
        let registry = Compositor.Registry(sources: [], database: client)
        let referer = try #require(URL(string: "https://legacy.test/x"))

        let headers = SourceHeaders.for(
            slug: "moe.gone.source", kind: .covers, url: cover, registry: registry, referer: referer
        )

        #expect(headers == ["Referer": "https://legacy.test/x", "Origin": "https://legacy.test"])
    }
}
