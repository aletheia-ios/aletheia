//
//  Bootstrap.swift
//  aletheia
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

            let compositor = try await Compositor.shared()

            phase = .seeding
            await compositor.registry.reconcile()

            phase = .cleaning
            await compositor.db.clean()

            phase = .applying
            compositor.rules.replace(await compositor.db.applySmartCollections())

            compositor.assets.sweep()
            compositor.downloads.sweep()
            compositor.recommendations.sweep()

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
                #endif

                await compositor.recommendationsService.followUpdates()
            }
        } catch {
            AppLog.shared.log("bootstrap failed - \(error)", level: .error, category: .app)
            phase = .failed(Failure(error, fallback: "Couldn't Start"))
        }
    }
}
