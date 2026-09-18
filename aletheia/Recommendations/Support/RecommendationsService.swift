//
//  RecommendationsService.swift
//  aletheia
//
//  Created by Angelo Carasig on 21/8/2026.
//

import BackgroundAssets
import Foundation

actor RecommendationsService: RecommenderService {
    private let options: [RecommendationModelOption]
    private var current: Recommender?
    private(set) var loadedPackId: String?
    private(set) var selectedPackId: String?

    private var continuation: AsyncStream<Bool>.Continuation?

    init(options: [RecommendationModelOption]) {
        self.options = options
        guard let selected = UserDefaults.standard.string(forKey: Preferences.Key.recommenderPackId)
        else { return }
        selectedPackId = selected
        guard let option = options.first(where: { $0.packId == selected }) else { return }
        loadedPackId = option.packId
        current = Self.build(option)
    }

    private static func build(_ option: RecommendationModelOption) -> Recommender {
        switch option.adapter {
        case .v01:
            return V01Recommender(source: .assetPack(id: option.packId, root: option.assetRoot))
        case .orihime:
            return OrihimeRecommender(
                source: .assetPack(id: option.packId, root: option.assetRoot))
        }
    }

    var descriptor: RecommenderDescriptor {
        get async {
            await current?.descriptor
                ?? RecommenderDescriptor(
                    slug: "none", name: "No Model",
                    formatVersion: 0, titleCount: 0,
                    encodesText: false, hasMetadata: false)
        }
    }

    func warm() async {
        await current?.warm()
    }

    func followUpdates() async {
        guard AssetPacks.isSupported, let packId = loadedPackId else { return }
        let updates = AssetPackManager.shared.statusUpdates(forAssetPackWithID: packId)
        do {
            try await AssetPackManager.shared.checkForUpdates()
        } catch {
            AppLog.shared.log(
                "manifest refresh failed - \(error)", level: .error, category: .recommendations)
        }
        for await update in updates {
            guard case .finished = update, loadedPackId == packId,
                  let option = options.first(where: { $0.packId == packId })
            else { continue }
            AppLog.shared.log("\(packId) update reloaded", category: .recommendations)
            let rebuilt = Self.build(option)
            current = rebuilt
            await rebuilt.warm()
        }
    }

    func prepare() async throws {
        guard let current else { throw RecommenderError.unavailable }
        try await current.prepare()
    }

    func prepare(_ option: RecommendationModelOption) async throws {
        try await Self.build(option).prepare()
    }

    func recommend(
        _ payload: Payload,
        ceiling: ContentCeiling,
        formats: Set<CatalogFormat>,
        limit: Int
    ) async throws -> RecommendationSet {
        guard let current else { throw RecommenderError.unavailable }
        return try await current.recommend(
            payload, ceiling: ceiling, formats: formats, limit: limit)
    }

    func select(_ option: RecommendationModelOption) {
        guard selectedPackId != option.packId else { return }
        selectedPackId = option.packId
        UserDefaults.standard.set(option.packId, forKey: Preferences.Key.recommenderPackId)
        continuation?.yield(pendingRestart)
    }

    func deselect(_ packId: String) {
        if loadedPackId == packId {
            current = nil
            loadedPackId = nil
        }
        if selectedPackId == packId {
            selectedPackId = nil
            UserDefaults.standard.removeObject(forKey: Preferences.Key.recommenderPackId)
        }
        continuation?.yield(pendingRestart)
    }

    private var pendingRestart: Bool {
        selectedPackId != nil && selectedPackId != loadedPackId
    }

    var pendingRestartUpdates: AsyncStream<Bool> {
        AsyncStream { continuation in
            self.continuation = continuation
            continuation.yield(pendingRestart)
            continuation.onTermination = { [weak self] _ in
                Task { await self?.clearContinuation() }
            }
        }
    }

    private func clearContinuation() {
        continuation = nil
    }
}
