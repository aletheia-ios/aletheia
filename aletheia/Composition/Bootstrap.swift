//
//  Bootstrap.swift
//  aletheia
//
//  Created by Angelo Carasig on 6/8/2026.
//

import SwiftUI
import Observation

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
            case .opening: 0.25
            case .seeding: 0.6
            case .cleaning: 0.85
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
            let database = try await Self.open()

            let compositor = Compositor(database: database)

            phase = .seeding
            await compositor.registry.seed()

            phase = .cleaning
            await compositor.db.clean()

            compositor.assets.sweep()
            compositor.downloads.sweep()

            compositor.refresh.register()
            compositor.downloads.register()
            compositor.refresh.catchUp()

            compositor.downloads.restore()

            compositor.trackers.hydrate()
            compositor.trackers.restore()

            await Notifier.prepare()

            self.compositor = compositor
            phase = .ready
        } catch {
            AppLog.shared.log("bootstrap FAILED - \(error)", level: .error, category: "bootstrap")
            phase = .failed(Failure(error, fallback: "Couldn't Start"))
        }
    }

    @concurrent
    private static func open() async throws -> DatabaseClient {
        try DatabaseClient()
    }
}
