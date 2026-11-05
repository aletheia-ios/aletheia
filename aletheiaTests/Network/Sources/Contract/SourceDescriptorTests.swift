//
//  SourceDescriptorTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Testing
@testable import aletheia

@Suite("SourceDescriptor")
struct SourceDescriptorTests {
    private let hosts = ["kagane.to", "api.example.com"]

    @Test
    func exactHost() {
        let declared = SourceDescriptor.declares("kagane.to", in: hosts)

        #expect(declared)
    }

    @Test
    func subdomain() {
        let declared = SourceDescriptor.declares("cdn.kagane.to", in: hosts)

        #expect(declared)
    }

    @Test
    func mixedCase() {
        let declared = SourceDescriptor.declares("Kagane.TO", in: hosts)

        #expect(declared)
    }

    @Test
    func lookalike() {
        let declared = SourceDescriptor.declares("evilkagane.to", in: hosts)

        #expect(!declared)
    }

    @Test
    func parent() {
        let declared = SourceDescriptor.declares("example.com", in: hosts)

        #expect(!declared)
    }

    @Test
    func unrelated() {
        let declared = SourceDescriptor.declares("static.mfcdn.net", in: hosts)

        #expect(!declared)
    }

    @Test
    func identityFromList() throws {
        let descriptor = FakeSource().descriptor
        let list = try #require(URL(string: "https://sources.aletheia.moe/index.json"))

        let identity = descriptor.identity(list: list)

        #expect(descriptor.shortFingerprint.count == 12)
        #expect(identity == "\(descriptor.shortFingerprint) · sources.aletheia.moe")
    }

    @Test
    func identityInstalledManually() {
        let descriptor = FakeSource().descriptor

        let identity = descriptor.identity(list: nil)

        #expect(identity == "\(descriptor.shortFingerprint) · installed manually")
    }

    @Test(arguments: [
            ("https://kagane.moe/x/y", "https://kagane.moe"),
            ("https://kagane.moe/", "https://kagane.moe"),
            ("https://kagane.moe", "https://kagane.moe"),
            ("https://kagane.moe:8443/x", "https://kagane.moe:8443"),
            ("https://kagane.moe:443/x", "https://kagane.moe"),
            ("http://kagane.moe:80/x", "http://kagane.moe"),
        ]
    )
    func originFromReferer(referer: String, origin: String) {
        let headers = SourceDescriptor.refererHeaders(URL(string: referer))

        #expect(headers["Origin"] == origin)
        #expect(headers["Referer"] == referer)
    }

    @Test
    func noReferer() {
        let headers = SourceDescriptor.refererHeaders(nil)

        #expect(headers.isEmpty)
    }

    @Test
    func requestHeadersCarryOrigin() {
        let source = FakeSource()

        let headers = source.requestHeaders

        #expect(headers["Origin"] != nil)
        #expect(headers["Referer"] == source.descriptor.referer.absoluteString)
    }

}
