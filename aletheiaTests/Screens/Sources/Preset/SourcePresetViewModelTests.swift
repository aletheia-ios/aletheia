//
//  SourcePresetViewModelTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Testing
@testable import aletheia

@MainActor
@Suite("SourcePresetViewModel")
struct SourcePresetViewModelTests {

    private let preset = SourcePreset(id: "popular", name: "Popular", order: 0)

    @Test
    func startsLoading() throws {
        let vm = SourcePresetViewModel(
            source: FakeSource(), preset: preset, database: try DatabaseClient(inMemory: ()))

        #expect(vm.isIdle)
    }

    @Test
    func loads() async throws {
        var source = FakeSource()
        source.stubs = [
            SeriesStub(slug: "a", title: "A", cover: nil),
            SeriesStub(slug: "b", title: "B", cover: nil),
        ]
        let vm = SourcePresetViewModel(
            source: source, preset: preset, database: try DatabaseClient(inMemory: ()))

        await vm.load()

        guard case .loaded(let items) = vm.phase else {
            Issue.record("expected loaded, got \(vm.phase)")
            return
        }
        #expect(items.map(\.slug) == ["a", "b"])
        #expect(!vm.isIdle)
    }

    @Test
    func fails() async throws {
        var source = FakeSource()
        source.failure = NetworkError.offline
        let vm = SourcePresetViewModel(
            source: source, preset: preset, database: try DatabaseClient(inMemory: ()))

        await vm.load()

        guard case .failed = vm.phase else {
            Issue.record("expected failed, got \(vm.phase)")
            return
        }
    }
}
