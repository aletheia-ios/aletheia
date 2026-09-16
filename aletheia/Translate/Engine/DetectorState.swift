//
//  DetectorState.swift
//  aletheia
//
//  Created by Angelo Carasig on 4/9/2026.
//

import BackgroundAssets
import Foundation
import Observation

@MainActor
@Observable
final class DetectorState {
    private(set) var status: AssetPack.Status = []
    private(set) var progress: Double?
    private(set) var errorMessage: String?

    @ObservationIgnored private var watcher: Task<Void, Never>?

    var isReady: Bool {
        status.contains(.downloaded)
    }

    var isDownloading: Bool {
        progress != nil
    }

    func watch() {
        guard watcher == nil, DetectorPack.isSupported else { return }

        watcher = Task { [weak self] in
            guard let self else { return }

            _ = try? await AssetPackManager.shared.checkForUpdates()

            if let status = await DetectorPack.status() {
                self.status = status
            }

            for await update in AssetPackManager.shared.statusUpdates(
                forAssetPackWithID: DetectorPack.id)
            {
                guard !Task.isCancelled else { return }
                self.apply(update)
            }
        }
    }

    private func apply(_ update: AssetPackManager.DownloadStatusUpdate) {
        switch update {
        case .began:
            progress = 0
            errorMessage = nil
        case .paused:
            break
        case .downloading(_, let fraction):
            progress = fraction.fractionCompleted
        case .finished:
            progress = nil
            status = .downloaded
        case .failed(_, let error):
            progress = nil
            errorMessage = error.localizedDescription
        @unknown default:
            break
        }
    }

    func download() {
        Task {
            do {
                try await DetectorPack.download()
                status = .downloaded
                errorMessage = nil
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    func remove() {
        Task {
            do {
                try await DetectorPack.remove()
                status = []
                errorMessage = nil
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
