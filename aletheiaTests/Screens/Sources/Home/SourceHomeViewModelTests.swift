//
//  SourceHomeViewModelTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Testing
@testable import aletheia

@MainActor
@Suite("SourceHomeViewModel")
struct SourceHomeViewModelTests {

    private func model(_ source: FakeSource) throws -> SourceHomeViewModel {
        let client = try DatabaseClient(inMemory: ())
        let installer = SourceInstaller(
            database: client, registry: Compositor.Registry(sources: [source], database: client),
            network: NetworkService())
        return SourceHomeViewModel(source: source, database: client, installer: installer)
    }

    private func stub(_ slug: String, cover: Bool = true) -> SeriesStub {
        SeriesStub(slug: slug, title: slug, cover: cover ? Seed.url.appending(path: slug) : nil)
    }

    @Test
    func noPresets() async throws {
        var source = FakeSource()
        source.stubs = [stub("a")]
        let vm = try model(source)

        await vm.loadHero()

        #expect(vm.heroEntries.isEmpty)
        #expect(!vm.isLoadingHero)
    }

    @Test
    func hiddenPresets() async throws {
        var source = FakeSource()
        source.presets = [SourcePreset(id: "p", name: "P", order: 0, hidden: true)]
        source.stubs = [stub("a")]
        let vm = try model(source)

        await vm.loadHero()

        #expect(vm.heroEntries.isEmpty)
        #expect(!vm.isLoadingHero)
    }

    @Test
    func uniqueCovered() async throws {
        var source = FakeSource()
        source.presets = [
            SourcePreset(id: "p1", name: "P1", order: 0),
            SourcePreset(id: "p2", name: "P2", order: 1),
        ]
        source.stubs = [stub("a"), stub("b"), stub("bare", cover: false)]
        let vm = try model(source)

        await vm.loadHero()

        #expect(vm.heroEntries.count == 2)
        #expect(Set(vm.heroEntries.map(\.slug)) == ["a", "b"])
        #expect(!vm.isLoadingHero)
    }

    @Test
    func capped() async throws {
        var source = FakeSource()
        source.presets = [SourcePreset(id: "p", name: "P", order: 0)]
        source.stubs = (0..<12).map { stub("s\($0)") }
        let vm = try model(source)

        await vm.loadHero()

        #expect(vm.heroEntries.count == 8)
    }

    @Test
    func failing() async throws {
        var source = FakeSource()
        source.presets = [SourcePreset(id: "p", name: "P", order: 0)]
        source.failure = NetworkError.offline
        let vm = try model(source)

        await vm.loadHero()

        #expect(vm.heroEntries.isEmpty)
        #expect(!vm.isLoadingHero)
    }
}
