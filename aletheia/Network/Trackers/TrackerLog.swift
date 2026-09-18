//
//  TrackerLog.swift
//  aletheia
//
//  Created by Angelo Carasig on 13/8/2026.
//

import Foundation

enum TrackerLog {
    static let category = AppLog.Category.trackers

    static func sent(_ tracker: Tracker, _ method: String, _ path: String) {
        AppLog.shared.log(
            "[\(tracker.rawValue)] request sent - \(method)", level: .debug, category: category)
    }

    static func received(
        _ tracker: Tracker,
        _ method: String,
        _ path: String,
        status: Int,
        bytes: Int
    ) {
        AppLog.shared.log(
            "[\(tracker.rawValue)] response received - \(status), \(bytes) bytes",
            level: .debug,
            category: category
        )
    }

    static func unreachable(_ tracker: Tracker, _ method: String, _ path: String, _ error: Error) {
        AppLog.shared.log(
            "[\(tracker.rawValue)] request failed - \(error)",
            level: .debug,
            category: category
        )
    }

    static func undecodable(
        _ tracker: Tracker, _ path: String, expected: Any.Type, error: Error, body: Data
    ) {
        AppLog.shared.log(
            "[\(tracker.rawValue)] response decoding failed - \(error)",
            level: .debug,
            category: category
        )
    }
}
