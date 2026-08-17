//
//  TrackerRestoreOutcome.swift
//  aletheia
//
//  Created by Angelo Carasig on 17/8/2026.
//

import Foundation

enum TrackerRestoreOutcome: Equatable, Sendable {
    case saved
    case failed(String)
    case skipped(String)
    case cancelled

    var reason: String? {
        switch self {
        case .failed(let reason), .skipped(let reason): reason
        case .saved, .cancelled: nil
        }
    }
}
