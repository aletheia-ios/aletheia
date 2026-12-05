//
//  RecommendationsService.swift
//  Aletheia
//
//  Created by Angelo Carasig on 6/10/2026.
//

import Foundation

protocol RecommenderPack: Actor {
    func prepare(verifying: Bool) async throws
    func recommend(_ seed: V3Seed, ceiling: Int32, limit: Int) async throws -> [Recommendation]
}

struct SimilarTitles: Sendable, Equatable {
    var main: [Recommendation]
    var themed: [ThemedRail]
}

struct ThemedRail: Sendable, Hashable, Identifiable {
    let name: String
    let picks: [Recommendation]

    var id: String { name }
}

struct StoryResult: Sendable, Hashable, Identifiable {
    let recommendation: Recommendation
    let inLibrary: Bool

    var id: Int32 { recommendation.id }
}

actor RecommendationsService {
    private let options: [RecommendationModelOption]
    private var packs: [String: any RecommenderPack] = [:]
    private(set) var selectedPackId: String?
    private var picking: Task<[Recommendation], Error>?

    init(options: [RecommendationModelOption]) {
        self.options = options
        let stored = UserDefaults.standard.string(forKey: Preferences.Key.recommenderPackId)
        if let stored, let option = options.first(where: { $0.packId == stored }),
            ModelDownloader.installed(option) != nil
        {
            selectedPackId = stored
        } else if stored != nil {
            UserDefaults.standard.removeObject(forKey: Preferences.Key.recommenderPackId)
        }
    }

    var isAvailable: Bool {
        guard let selected else { return false }
        return ModelDownloader.installed(selected) != nil
    }

    func release(_ reason: String) {
        picking?.cancel()
        guard !packs.isEmpty else { return }
        packs.removeAll()
        AppLog.shared.log(
            "\(selected?.name ?? "model") released - \(reason)", category: .recommendations)
    }

    func install(_ option: RecommendationModelOption) async throws {
        let pack = option.pack()
        packs[option.packId] = pack
        do {
            try await pack.prepare(verifying: true)
        } catch {
            packs[option.packId] = nil
            throw error
        }
        selectedPackId = option.packId
        UserDefaults.standard.set(option.packId, forKey: Preferences.Key.recommenderPackId)
        for packId in packs.keys where packId != option.packId { packs[packId] = nil }
    }

    func remove(_ option: RecommendationModelOption) throws {
        packs[option.packId] = nil
        if selectedPackId == option.packId {
            selectedPackId = nil
            UserDefaults.standard.removeObject(forKey: Preferences.Key.recommenderPackId)
        }
        try FileManager.default.removeItem(at: option.directory())
    }

    var readsLibrary: Bool {
        isAvailable && selected?.contract == V4Pack.contract
    }

    func similar(_ seed: V3Seed, ceiling: Int32, limit: Int, library: [LibrarySeries]) async throws
        -> SimilarTitles
    {
        guard let selected else { throw ModelError.unavailable }
        let pack = pack(for: selected)
        if let pack = pack as? V4Pack {
            return try await pack.similar(seed, ceiling: ceiling, limit: limit, library: library)
        }
        return SimilarTitles(
            main: try await pack.recommend(seed, ceiling: ceiling, limit: limit), themed: [])
    }

    var selectedBuild: String? {
        guard let selected, let installed = ModelDownloader.installed(selected) else { return nil }
        return "\(selected.packId) \(installed.version)"
    }

    func picked(_ library: [LibrarySeries], now: Date) async throws -> [Recommendation] {
        let pack = try v4()

        return try await track { try await pack.picked(library, now: now) }
    }

    func track(_ work: @escaping @Sendable () async throws -> [Recommendation]) async throws
        -> [Recommendation]
    {
        let task = Task { try await work() }
        picking = task

        defer {
            if picking == task { picking = nil }
        }

        return try await withTaskCancellationHandler {
            try await task.value
        } onCancel: {
            task.cancel()
        }
    }

    func cards(_ ids: [Int32]) async throws -> [Recommendation] {
        try await v4().cards(ids)
    }

    func matched(_ library: [LibrarySeries]) async throws -> [Recommendation?] {
        try await v4().matched(library)
    }

    func owned(_ library: [LibrarySeries]) async throws -> Set<Int32> {
        try await v4().owned(library)
    }

    func prepareSearch(progress: @escaping @Sendable (Double) -> Void) async throws {
        try await v4().prepareSearch(progress: progress)
    }

    func search(_ text: String, library: [LibrarySeries], limit: Int) async throws -> [StoryResult]
    {
        try await v4().search(text, library: library, limit: limit)
    }

    private func v4() throws -> V4Pack {
        guard let selected, readsLibrary, let pack = pack(for: selected) as? V4Pack else {
            throw ModelError.unavailable
        }
        return pack
    }

    private var selected: RecommendationModelOption? {
        options.first { $0.packId == selectedPackId }
    }

    private func pack(for option: RecommendationModelOption) -> any RecommenderPack {
        if let pack = packs[option.packId] { return pack }
        let pack = option.pack()
        packs[option.packId] = pack
        return pack
    }
}
