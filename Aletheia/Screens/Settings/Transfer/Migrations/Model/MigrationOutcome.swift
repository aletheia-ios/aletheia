//
//  MigrationOutcome.swift
//  Aletheia
//
//  Created by Angelo Carasig on 18/8/2026.
//

import Foundation

enum MigrationOutcome: Equatable, Sendable {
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
