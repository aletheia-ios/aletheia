//
//  PickedForYouModel.swift
//  Aletheia
//
//  Created by Angelo Carasig on 18/10/2026.
//

import Foundation
import Observation

protocol PicksSource: Actor {
    var readsLibrary: Bool { get }
    var selectedBuild: String? { get }
    func cards(_ ids: [Int32]) async throws -> [Recommendation]
    func picked(_ library: [LibrarySeries], now: Date) async throws -> [Recommendation]
}

extension RecommendationsService: PicksSource {}

@MainActor
@Observable
final class PickedForYouModel {
    enum Phase: Equatable {
        case hidden
        case pending
        case content
        case empty
    }

    private(set) var phase: Phase = .hidden
    private(set) var picks: [Recommendation] = []

    @ObservationIgnored private(set) var running: Task<Void, Never>?
    @ObservationIgnored private let service: any PicksSource
    @ObservationIgnored private let database: DatabaseClient

    private enum Rule {
        static let shown = 20
        static let file = "picked-for-you.json"
    }

    private struct Cache: Codable {
        let build: String
        let day: Int
        let ids: [Int32]
    }

    @ObservationIgnored var showing = false

    init(service: any PicksSource, database: DatabaseClient) {
        self.service = service
        self.database = database
    }

    func resume() {
        guard phase == .pending else { return }
        load()
    }

    func load() {
        guard running == nil else { return }
        running = Task(priority: .utility) { [service, database] in
            var cut = false
            defer {
                running = nil
                if cut, showing, phase == .pending { load() }
            }
            guard await service.readsLibrary, let build = await service.selectedBuild else {
                phase = .hidden
                picks = []
                return
            }
            let day = Date.now.localDayKey

            do {
                #if DEBUG
                    try await DemoMode.park("picks")
                #endif

                if let cache = Self.cached(), cache.build == build, cache.day == day {
                    show(try await service.cards(cache.ids))
                    return
                }
                if picks.isEmpty { phase = .pending }
                let library = try await LibrarySeries.read(from: database, reads: true)
                let next = Array(try await service.picked(library, now: .now).prefix(Rule.shown))
                guard !Task.isCancelled else { return }
                Self.store(Cache(build: build, day: day, ids: next.map(\.id)))
                show(next)
            } catch {
                guard !Failure.isCancellation(error) else {
                    cut = !Task.isCancelled
                    return
                }
                AppLog.shared.log(
                    "picked for you failed - \(error)", level: .error, category: .recommendations)
                if picks.isEmpty { phase = .hidden }
            }
        }
    }

    private func show(_ next: [Recommendation]) {
        #if DEBUG
            let next = DemoMode.holds("picks-empty") ? [] : next
        #endif

        picks = next
        phase = next.isEmpty ? .empty : .content
    }

    private nonisolated static var url: URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appending(path: Rule.file)
    }

    private nonisolated static func cached() -> Cache? {
        guard let url, let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Cache.self, from: data)
    }

    private nonisolated static func store(_ cache: Cache) {
        guard let url, let data = try? JSONEncoder().encode(cache) else { return }
        try? data.write(to: url, options: .atomic)
    }
}
