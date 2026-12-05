//
//  SourceStateTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Testing

@testable import Aletheia

@Suite("SourceState")
struct SourceStateTests {

    private func record(installed: Bool = true, disabled: Bool = false) -> SourceRecord {
        SourceRecord(
            slug: "moe.test.source", name: "Test", hash: "", baseURL: Seed.url, referer: Seed.url,
            disabled: disabled, installed: installed)
    }

    private var unconfigured: FakeSource {
        var source = FakeSource()
        source.missingSettings = [
            .text(id: "host", name: "Host", placeholder: nil, optional: false)
        ]
        return source
    }

    @Test
    func uninstalled() {
        let state = SourceState(
            record: record(installed: false), source: FakeSource(), obsolete: true)

        #expect(state == .disconnected)
    }

    @Test
    func noSource() {
        let state = SourceState(record: record(disabled: true), source: nil, obsolete: false)

        #expect(state == .disconnected)
    }

    @Test
    func disabled() {
        let state = SourceState(
            record: record(disabled: true), source: unconfigured, obsolete: true)

        #expect(state == .disabled)
    }

    @Test
    func unconfiguredState() {
        let state = SourceState(record: record(), source: unconfigured, obsolete: true)

        #expect(state == .unconfigured)
    }

    @Test
    func obsolete() {
        let state = SourceState(record: record(), source: FakeSource(), obsolete: true)

        #expect(state == .obsolete)
    }

    @Test
    func available() {
        let state = SourceState(record: record(), source: FakeSource(), obsolete: false)

        #expect(state == .available)
    }
}
