//
//  Bootstrap.swift
//  Aletheia
//
//  Created by Angelo Carasig on 6/8/2026.
//

import Observation
import SwiftUI

@MainActor
@Observable
final class Bootstrap {
    enum Phase: Equatable {
        case idle
        case opening
        case seeding
        case cleaning
        case applying
        case ready
        case failed(Failure)

        var label: String {
            switch self {
            case .idle: "Starting"
            case .opening: "Preparing database"
            case .seeding: "Checking sources"
            case .cleaning: "Tidying up"
            case .applying: "Applying smart filters"
            case .ready: "Ready"
            case .failed: "Couldn't start"
            }
        }

        var progress: Double {
            switch self {
            case .idle: 0
            case .opening: 0.3
            case .seeding: 0.6
            case .cleaning: 0.8
            case .applying: 0.92
            case .ready, .failed: 1
            }
        }
    }

    private(set) var phase: Phase = .idle
    private(set) var compositor: Compositor?

    func run() async {
        switch phase {
        case .idle, .failed: break
        default: return
        }

        do {
            phase = .opening

            #if DEBUG
                try await DemoMode.park("bootstrap")
                try DemoMode.fault("bootstrap")
            #endif

            Signposts.begin(.openDatabase)
            let compositor = try await Compositor.shared()
            Signposts.end(.openDatabase)

            phase = .seeding
            Signposts.begin(.seedSources)
            await compositor.registry.reconcile()
            Signposts.end(.seedSources)

            #if DEBUG
                await DemoLibrary.prepare(compositor)
            #endif

            phase = .cleaning
            Signposts.begin(.cleanUp)
            await compositor.db.clean()
            Signposts.end(.cleanUp)

            phase = .applying
            Signposts.begin(.applySmartCollections)
            compositor.rules.replace(await compositor.db.applySmartCollections())
            Signposts.end(.applySmartCollections)

            Signposts.begin(.startServices)
            compositor.assets.sweep()
            compositor.downloads.sweep()
            await Task.detached(priority: .userInitiated) { ModelPlans.sweep() }.value

            compositor.refresh.register()
            compositor.downloads.register()
            compositor.recommendations.register()
            compositor.refresh.catchUp()
            compositor.metadata.catchUp()

            compositor.refresh.schedule()
            compositor.metadata.schedule()

            compositor.downloads.watchNetwork()
            compositor.downloads.restore()

            compositor.trackers.hydrate()
            compositor.trackers.restore()

            await Notifier.prepare()
            Signposts.end(.startServices)

            Signposts.begin(.homeReady)
            self.compositor = compositor
            phase = .ready

            Task(priority: .utility) {
                await AssetPacks.removeLegacy()
            }
        } catch {
            AppLog.shared.log("bootstrap failed - \(error)", level: .error, category: .app)
            phase = .failed(Failure(error, fallback: "Couldn't Start"))
        }
    }
}
