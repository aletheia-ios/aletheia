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

            #if DEBUG
                Self.wipe()
            #endif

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
            }
        } catch {
            AppLog.shared.log("bootstrap FAILED - \(error)", level: .error, category: "bootstrap")
            phase = .failed(Failure(error, fallback: "Couldn't Start"))
        }
    }

    #if DEBUG
        private static func wipe() {
            guard Constants.Debug.wipesAnything else { return }

            let manager = FileManager.default
            var targets: [URL] = []

            if Constants.Debug.wipesLibraryOnLaunch {
                let database = Constants.Paths.database
                targets += [
                    database,
                    database.appendingPathExtension("wal"),
                    database.appendingPathExtension("shm"),
                    Constants.Paths.covers,
                    Constants.Paths.downloads,
                    Constants.Paths.panels,
                ]
            }

            if Constants.Debug.wipesSourcesOnLaunch {
                targets.append(Constants.Paths.sources)
            }

            for target in targets where manager.fileExists(atPath: target.path(percentEncoded: false)
            ) {
                do {
                    try manager.removeItem(at: target)
                } catch {
                    AppLog.shared.log(
                        "debug wipe could not remove \(target.lastPathComponent) - \(error)",
                        level: .warning,
                        category: "bootstrap"
                    )
                }
            }

            AppLog.shared.log(
                "DEBUG WIPE ran at launch - library: \(Constants.Debug.wipesLibraryOnLaunch), sources: \(Constants.Debug.wipesSourcesOnLaunch)",
                level: .warning,
                category: "bootstrap"
            )
        }
    #endif
}
