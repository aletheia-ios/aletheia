//
//  RecommendationsService.swift
//  aletheia
//
//  Created by Angelo Carasig on 6/10/2026.
//

import Foundation

actor RecommendationsService {
    private let options: [RecommendationModelOption]
    private var packs: [String: V3Pack] = [:]
    private(set) var selectedPackId: String?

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

    func warm() async {
        guard let selected else { return }
        do {
            try await pack(for: selected).prepare(verifying: false)
        } catch {
            AppLog.shared.log(
                "\(selected.packId) failed to load - \(Self.describe(error))", level: .error,
                category: .recommendations)
        }
    }

    func install(_ option: RecommendationModelOption) async throws {
        let pack = V3Pack(option: option)
        packs[option.packId] = pack
        do {
            try await pack.prepare(verifying: true)
        } catch {
            packs[option.packId] = nil
            AppLog.shared.log(
                "\(option.packId) install failed - \(Self.describe(error))", level: .error,
                category: .recommendations)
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

    func recommend(_ seed: V3Seed, ceiling: Int32, limit: Int) async throws -> [Recommendation] {
        guard let selected else { throw ModelError.unavailable }
        return try await pack(for: selected).recommend(seed, ceiling: ceiling, limit: limit)
    }

    private var selected: RecommendationModelOption? {
        options.first { $0.packId == selectedPackId }
    }

    private func pack(for option: RecommendationModelOption) -> V3Pack {
        if let pack = packs[option.packId] { return pack }
        let pack = V3Pack(option: option)
        packs[option.packId] = pack
        return pack
    }

    private static func describe(_ error: Error) -> String {
        (error as? ModelError)?.detail ?? "\(error)"
    }
}
