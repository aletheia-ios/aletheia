//
//  Bootstrap.swift
//  aletheia
//
//  Created by Angelo Carasig on 6/8/2026.
//

import BackgroundAssets
import Observation
import SwiftUI
import System

@MainActor
@Observable
final class Bootstrap {
    enum Phase: Equatable {
        case idle
        case opening
        case seeding
        case cleaning
        case ready
        case failed(Failure)

        var label: String {
            switch self {
            case .idle: "Starting"
            case .opening: "Preparing database"
            case .seeding: "Installing sources"
            case .cleaning: "Tidying up"
            case .ready: "Ready"
            case .failed: "Couldn't start"
            }
        }

        var progress: Double {
            switch self {
            case .idle: 0
            case .opening: 0.3
            case .seeding: 0.65
            case .cleaning: 0.9
            case .ready, .failed: 1
            }
        }
    }

    private(set) var phase: Phase = .idle
    private(set) var compositor: Compositor?

    @ObservationIgnored var bypass = Bypass()

    func run() async {
        switch phase {
        case .idle, .failed: break
        default: return
        }

        do {
            phase = .opening
            let compositor = try await Compositor.shared()

            phase = .seeding
            await compositor.registry.seed()

            phase = .cleaning
            await compositor.db.clean()

            compositor.assets.sweep()
            compositor.downloads.sweep()

            compositor.refresh.register()
            compositor.downloads.register()
            compositor.refresh.catchUp()
            compositor.metadata.catchUp()

            compositor.refresh.schedule()
            compositor.metadata.schedule()

            compositor.downloads.restore()

            compositor.trackers.hydrate()
            compositor.trackers.restore()

            await Notifier.prepare()

            self.compositor = compositor
            phase = .ready

            Task(priority: .utility) {
                await compositor.recommender.warm()

                #if DEBUG
                    await Task.detached { ModelBundle.probe() }.value
                    await ModelBundle.probe(compositor.recommender)

                    do {
                        let pack = try await AssetPackManager.shared.assetPack(
                            withID: "protostar-1-0-0")
                        AppLog.shared.log(
                            "asset pack probe - requesting protostar-1-0-0 (\(pack.downloadSize) bytes)",
                            category: "backgroundAssets")
                        try await AssetPackManager.shared.ensureLocalAvailability(of: pack)
                        AppLog.shared.log(
                            "asset pack probe - protostar-1-0-0 is now locally available",
                            category: "backgroundAssets")

                        let manifest = try AssetPackManager.shared.contents(
                            at: FilePath("protostar-1-0-0-2026.08/manifest.json"),
                            searchingInAssetPackWithID: "protostar-1-0-0")
                        AppLog.shared.log(
                            "asset pack probe - read manifest.json (\(manifest.count) bytes) from protostar-1-0-0",
                            category: "backgroundAssets")
                    } catch {
                        AppLog.shared.log(
                            "asset pack probe FAILED - \(error)",
                            level: .error, category: "backgroundAssets")
                    }
                #endif
            }
        } catch {
            AppLog.shared.log("bootstrap FAILED - \(error)", level: .error, category: "bootstrap")
            phase = .failed(Failure(error, fallback: "Couldn't Start"))
        }
    }
}
