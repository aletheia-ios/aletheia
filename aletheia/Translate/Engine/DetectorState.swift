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
    enum Phase {
        case missing
        case downloading
        case failed
        case ready
    }

    static let shared = DetectorState()

    private(set) var status: AssetPack.Status = []
    private(set) var progress: Double?
    private(set) var errorMessage: String?
    private(set) var phase = Phase.missing
    private(set) var isBusy = false

    @ObservationIgnored private var refreshing = false

    var isReady: Bool { phase == .ready }
    var isDownloaded: Bool { status.contains(.downloaded) }

    private init() {}

    func observe() async {
        guard DetectorPack.isSupported else { return }
        let updates = AssetPackManager.shared.statusUpdates(forAssetPackWithID: DetectorPack.id)
        _ = try? await AssetPackManager.shared.checkForUpdates()
        guard !Task.isCancelled else { return }
        await refresh()
        for await update in updates {
            guard !Task.isCancelled else { return }
            await apply(update)
        }
    }

    private func apply(_ update: AssetPackManager.DownloadStatusUpdate) async {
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
            await refresh()
        case .failed(_, let error):
            progress = nil
            present(error)
        @unknown default:
            break
        }
    }

    private func refresh() async {
        guard !isBusy, !refreshing else { return }
        refreshing = true
        defer { refreshing = false }
        status = await DetectorPack.status() ?? []
        progress = status.contains(.downloading) ? progress ?? 0 : nil
        guard status.contains(.downloaded) else {
            phase = status.contains(.downloading) ? .downloading : .missing
            return
        }
        await prepare()
    }

    private func prepare() async {
        do {
            try await BubbleFinder.shared.prepare()
            phase = .ready
            errorMessage = nil
        } catch {
            guard !status.contains(.downloading) else {
                phase = .downloading
                return
            }
            phase = .failed
            present(error)
        }
    }

    private func present(_ error: Error) {
        guard !Failure.isCancellation(error) else { return }
        AppLog.shared.log("detector failed - \(error)", level: .error, category: .translate)
        errorMessage = "Couldn't load the bubble detector. Try again or redownload it."
    }

    func download() {
        guard !isBusy else { return }
        isBusy = true
        progress = 0
        errorMessage = nil
        Task {
            defer {
                isBusy = false
                progress = nil
            }
            do {
                try await DetectorPack.download()
                status = .downloaded
                progress = nil
                await prepare()
            } catch {
                status = await DetectorPack.status() ?? []
                phase = status.contains(.downloaded) ? .failed : .missing
                present(error)
            }
        }
    }

    func remove() {
        guard !isBusy else { return }
        isBusy = true
        phase = .missing
        errorMessage = nil
        Task {
            defer {
                isBusy = false
                progress = nil
            }
            do {
                try await BubbleFinder.shared.remove()
                status = []
                errorMessage = nil
            } catch {
                status = await DetectorPack.status() ?? []
                phase = status.contains(.downloaded) ? .failed : .missing
                present(error)
            }
        }
    }
}
