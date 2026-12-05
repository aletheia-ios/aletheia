//
//  PickedForYouModelTests.swift
//  Tests
//
//  Created by Angelo Carasig on 15/11/2026.
//

import Foundation
import Testing

@testable import Aletheia

@MainActor
@Suite("PickedForYouModel", .timeLimit(.minutes(1)))
struct PickedForYouModelTests {

    private actor CutSource: PicksSource {
        let readsLibrary = true
        let selectedBuild: String? = UUID().uuidString
        let started: AsyncStream<Void>
        private let signal: AsyncStream<Void>.Continuation
        private(set) var builds = 0
        private var held: CheckedContinuation<Void, Never>?

        init() {
            (started, signal) = AsyncStream.makeStream(of: Void.self)
        }

        func picked(_ library: [LibrarySeries], now: Date) async throws -> [Recommendation] {
            builds += 1
            guard builds == 1 else {
                return [
                    Recommendation(
                        id: 1, title: "Series", cover: nil, synopsis: nil, tags: [], creators: [],
                        type: .other, classification: .Unknown, publication: .Ongoing, year: nil)
                ]
            }

            await withCheckedContinuation {
                held = $0
                signal.yield()
            }
            throw CancellationError()
        }

        func cards(_ ids: [Int32]) async throws -> [Recommendation] { [] }

        func cut() {
            held?.resume()
            held = nil
        }
    }

    private func model() throws -> PickedForYouModel {
        PickedForYouModel(
            service: RecommendationsService(options: []), database: try DatabaseClient(inMemory: ())
        )
    }

    private func model(_ source: CutSource) throws -> PickedForYouModel {
        PickedForYouModel(service: source, database: try DatabaseClient(inMemory: ()))
    }

    @Test
    func resumeIgnoresIdleModel() throws {
        let model = try model()

        model.resume()

        #expect(model.phase == .hidden)
        #expect(model.picks.isEmpty)
    }

    @Test
    func releaseWithoutBuild() async {
        let service = RecommendationsService(options: [])

        await service.release("test")
        await service.release("test again")

        #expect(await service.isAvailable == false)
    }

    @Test
    func releaseCancelsBuild() async throws {
        let service = RecommendationsService(options: [])
        let (started, signal) = AsyncStream.makeStream(of: Void.self)
        let build = Task {
            try await service.track {
                signal.yield()
                try await Task.sleep(for: .seconds(600))

                return []
            }
        }
        await started.first { _ in true }

        await service.release("test")

        await #expect(throws: CancellationError.self) { try await build.value }
    }

    @Test
    func resumeBeforeUnwind() async throws {
        let source = CutSource()
        let model = try model(source)
        model.load()
        await source.started.first { _ in true }

        model.showing = true
        model.resume()
        let resumed = await source.builds
        await source.cut()
        await until { model.phase == .content }

        #expect(resumed == 1)
        #expect(await source.builds == 2)
        #expect(model.picks.map(\.id) == [1])
    }

    @Test
    func resumeAfterUnwind() async throws {
        let source = CutSource()
        let model = try model(source)
        model.load()
        await source.started.first { _ in true }
        let build = try #require(model.running)
        await source.cut()
        await build.value
        let unwound = model.phase

        model.showing = true
        model.resume()
        await until { model.phase == .content }

        #expect(unwound == .pending)
        #expect(await source.builds == 2)
    }

    @Test
    func releaseWhileShowingRebuilds() async throws {
        let source = CutSource()
        let model = try model(source)
        model.showing = true
        model.load()
        await source.started.first { _ in true }

        await source.cut()
        await until { model.phase == .content }

        #expect(await source.builds == 2)
    }
}
