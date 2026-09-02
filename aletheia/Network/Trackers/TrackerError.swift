//
//  TrackerError.swift
//  aletheia
//
//  Created by Angelo Carasig on 10/8/2026.
//

import Foundation

enum TrackerError: DescribableError, Equatable {
    case notConfigured
    case signedOut
    case reauthenticationRequired
    case throttled(retryAfter: TimeInterval?)
    case cancelled
    case rejected(String)
    case notFound
    case unavailable
    case offline

    var isTerminal: Bool {
        switch self {
        case .notConfigured, .signedOut, .reauthenticationRequired: true
        default: false
        }
    }

    var isRetryable: Bool {
        !isTerminal && self != .cancelled && self != .notFound
    }

    var errorDescription: String? {
        switch self {
        case .notConfigured: "Tracking isn't available in this build"
        case .signedOut: "Not signed in"
        case .reauthenticationRequired: "Sign in again to keep tracking"
        case .throttled: "Too many requests"
        case .cancelled: "Cancelled"
        case .rejected(let reason): reason
        case .notFound: "Entry not found"
        case .unavailable: "The tracker isn't responding"
        case .offline: "No internet connection"
        }
    }

    var failureReason: String? {
        switch self {
        case .notConfigured: "This copy of the app was built without tracking credentials."
        case .signedOut: "Connect an account to sync your progress."
        case .reauthenticationRequired:
            "Your sign-in has expired. Sign in again to keep syncing."
        case .throttled: "Rate limited. Will retry."
        case .cancelled: nil
        case .rejected: "The service refused the change."
        case .notFound:
            "The tracker no longer lists this entry. It may have been merged or removed."
        case .unavailable: "Might be down. Will retry."
        case .offline: "Your progress is still saved here. This will retry on its own."
        }
    }
}
