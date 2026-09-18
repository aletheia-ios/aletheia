//
//  RecommendationsViewModel.swift
//  aletheia
//
//  Created by Angelo Carasig on 21/8/2026.
//

import BackgroundAssets
import Foundation
import Observation

@MainActor
@Observable
final class RecommendationsViewModel {
    enum Operation: Equatable {
        case downloading
        case installing
        case removing

        var label: String {
            switch self {
            case .downloading: "Downloading"
            case .installing: "Installing"
            case .removing: "Removing"
            }
        }
    }

    struct ModelState {
        var status: AssetPack.Status = []
        var progress: Double?
        var operation: Operation?
        var failure: Failure?
    }

    private(set) var states: [String: ModelState] = [:]
    private(set) var selectedPackId: String?

    @ObservationIgnored private var service: RecommendationsService?

    var isBusy: Bool {
        states.values.contains { $0.operation != nil }
    }

    func observe(service: RecommendationsService) async {
        self.service = service
        selectedPackId = await service.selectedPackId
        guard AssetPacks.isSupported, !Task.isCancelled else { return }

        await withTaskGroup(of: Void.self) { group in
            group.addTask {
                do {
                    try await AssetPackManager.shared.checkForUpdates()
                } catch {
                    guard !Failure.isCancellation(error) else { return }
                    AppLog.shared.log(
                        "manifest refresh failed - \(error)", level: .error, category: .recommendations)
                }
            }
            for option in RecommendationModelOption.all {
                group.addTask { await self.watch(option) }
            }
        }
    }

    func isDownloaded(_ option: RecommendationModelOption) -> Bool {
        states[option.packId]?.status.contains(.downloaded) ?? false
    }

    func isSelected(_ option: RecommendationModelOption) -> Bool {
        option.packId == selectedPackId
    }

    func isDownloading(_ option: RecommendationModelOption) -> Bool {
        let state = states[option.packId]
        return state?.progress != nil || state?.status.contains(.downloading) == true
    }

    private func watch(_ option: RecommendationModelOption) async {
        do {
            let status = try await AssetPackManager.shared.status(ofAssetPackWithID: option.packId)
            guard !Task.isCancelled else { return }
            states[option.packId, default: ModelState()].status = status
            if !status.contains(.downloading) {
                states[option.packId, default: ModelState()].progress = nil
            }
        } catch {
            guard !Task.isCancelled else { return }
            states[option.packId, default: ModelState()].failure = Failure(
                presenting: error, fallback: "Couldn't Check Model")
        }

        for await update in AssetPackManager.shared.statusUpdates(forAssetPackWithID: option.packId) {
            guard !Task.isCancelled else { return }
            apply(update, to: option.packId)
        }
    }

    private func apply(_ update: AssetPackManager.DownloadStatusUpdate, to packId: String) {
        switch update {
        case .began:
            states[packId, default: ModelState()].progress = 0
            states[packId, default: ModelState()].failure = nil
        case .paused:
            break
        case .downloading(_, let progress):
            states[packId, default: ModelState()].progress = progress.fractionCompleted
        case .finished:
            states[packId, default: ModelState()].progress = nil
            states[packId, default: ModelState()].status = .downloaded
        case .failed(_, let error):
            states[packId, default: ModelState()].progress = nil
            states[packId, default: ModelState()].status.remove(.downloading)
            states[packId, default: ModelState()].failure = Failure(
                presenting: error, fallback: "Couldn't Download Model")
        @unknown default:
            break
        }
    }

    func download(_ option: RecommendationModelOption) {
        install(option, download: true)
    }

    func select(_ option: RecommendationModelOption) {
        install(option, download: false)
    }

    private func install(_ option: RecommendationModelOption, download: Bool) {
        guard !isBusy, let service else { return }
        states[option.packId, default: ModelState()].operation = download ? .downloading : .installing
        states[option.packId, default: ModelState()].failure = nil

        Task {
            defer {
                states[option.packId, default: ModelState()].operation = nil
                states[option.packId, default: ModelState()].progress = nil
            }
            do {
                guard AssetPacks.isSupported else { throw AssetPacks.Unsupported() }
                if download {
                    let pack = try await AssetPackManager.shared.assetPack(withID: option.packId)
                    try await AssetPackManager.shared.ensureLocalAvailability(of: pack)
                    states[option.packId, default: ModelState()].status = .downloaded
                }
                states[option.packId, default: ModelState()].operation = .installing
                try await service.prepare(option)
                await service.select(option)
                selectedPackId = option.packId
            } catch {
                states[option.packId, default: ModelState()].status.remove(.downloading)
                AppLog.shared.log(
                    "model installation failed for \(option.packId) - \(error)",
                    level: .error, category: .recommendations)
                states[option.packId, default: ModelState()].failure = Failure(
                    presenting: error, fallback: "Couldn't Install Model")
            }
        }
    }

    func remove(_ option: RecommendationModelOption) {
        guard !isBusy, let service else { return }
        states[option.packId, default: ModelState()].operation = .removing
        states[option.packId, default: ModelState()].failure = nil

        Task {
            defer { states[option.packId, default: ModelState()].operation = nil }
            do {
                guard AssetPacks.isSupported else { throw AssetPacks.Unsupported() }
                if option.adapter == .orihime {
                    try await OrihimeModelCache.shared.remove(packId: option.packId)
                }
                try await AssetPackManager.shared.remove(assetPackWithID: option.packId)
                states[option.packId, default: ModelState()].status = []
                await service.deselect(option.packId)
                selectedPackId = await service.selectedPackId
            } catch {
                AppLog.shared.log(
                    "model removal failed for \(option.packId) - \(error)",
                    level: .error, category: .recommendations)
                states[option.packId, default: ModelState()].failure = Failure(
                    presenting: error, fallback: "Couldn't Remove Model")
            }
        }
    }
}
