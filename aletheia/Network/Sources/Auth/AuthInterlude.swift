//
//  AuthInterlude.swift
//  aletheia
//
//  Created by Angelo Carasig on 22/9/2026.
//

import Foundation
import Synchronization

enum AuthInterlude {
    private struct State {
        var since: ContinuousClock.Instant?
        var total: Duration = .zero
    }

    private static let state = Mutex(State())

    static func began() {
        state.withLock { state in
            guard state.since == nil else { return }
            state.since = ContinuousClock.now
        }
    }

    static func ended() {
        state.withLock { state in
            guard let since = state.since else { return }
            state.total += ContinuousClock.now - since
            state.since = nil
        }
    }

    static var elapsed: Duration {
        state.withLock { state in
            guard let since = state.since else { return state.total }
            return state.total + (ContinuousClock.now - since)
        }
    }
}
