//
//  SourceDescriptorTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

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
}
