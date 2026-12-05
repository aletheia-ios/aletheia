//
//  DemoSourcesTests.swift
//  Tests
//
//  Created by Angelo Carasig on 20/10/2026.
//

import Foundation
import Testing

@testable import Aletheia

@Suite("DemoSources")
final class DemoSourcesTests {
    private let icons = FileManager.default.temporaryDirectory
        .appending(path: "demo-icons-\(UUID())", directoryHint: .isDirectory)

    deinit {
        try? FileManager.default.removeItem(at: icons)
    }

    @Test
    func mapped() throws {
        let sources = DemoSources(cities: ["demo.alpha": "New York"], icons: icons)

        let city = try #require(sources.city(for: "demo.alpha"))

        #expect(city.name == "New York")
        #expect(city.baseURL.absoluteString == "https://newyork.example/")
    }

    @Test
    func icon() throws {
        let sources = DemoSources(cities: ["demo.alpha": "Melbourne"], icons: icons)

        let first = try #require(sources.city(for: "demo.alpha")).icon

        #expect(FileManager.default.fileExists(atPath: first.path()))
        #expect(try #require(sources.city(for: "demo.alpha")).icon == first)
    }

    @Test
    func folded() throws {
        let sources = DemoSources(
            cities: ["demo.alpha": "São Paulo", "demo.beta": "St. John's"], icons: icons)

        #expect(
            try #require(sources.city(for: "demo.alpha")).baseURL.absoluteString
                == "https://saopaulo.example/")
        #expect(
            try #require(sources.city(for: "demo.beta")).baseURL.absoluteString
                == "https://stjohns.example/")
    }

    @Test
    func unusable() {
        #expect(
            DemoSources(cities: ["demo.alpha": "!!!"], icons: icons).city(for: "demo.alpha") == nil)
    }

    @Test
    func unmapped() {
        #expect(DemoSources(cities: [:], icons: icons).city(for: "demo.beta") == nil)
    }

    @Test
    func pingDown() {
        let down = PingResult(status: .down(.offline), latency: nil)

        let result = DemoSources.reachable(down, replaying: true)

        #expect(result.status == .healthy)
        #expect(result.latency == DemoSources.pingLatency)
    }

    @Test
    func pingUntouched() {
        let down = PingResult(status: .down(.offline), latency: nil)
        let slow = PingResult(status: .slow, latency: .milliseconds(900))

        #expect(DemoSources.reachable(down, replaying: false).status == .down(.offline))
        #expect(DemoSources.reachable(slow, replaying: true).latency == .milliseconds(900))
    }
}
