//
//  MetadataRefreshInterval.swift
//  Aletheia
//
//  Created by Angelo Carasig on 17/8/2026.
//

import Foundation

enum MetadataRefreshInterval: String, CaseIterable, Identifiable {
    case off
    case weekly
    case biweekly
    case monthly

    var id: String { rawValue }

    var label: String {
        switch self {
        case .off: "Off"
        case .weekly: "Every Week"
        case .biweekly: "Every 2 Weeks"
        case .monthly: "Every Month"
        }
    }

    var seconds: TimeInterval? {
        switch self {
        case .off: nil
        case .weekly: 7 * 24 * 60 * 60
        case .biweekly: 14 * 24 * 60 * 60
        case .monthly: 30 * 24 * 60 * 60
        }
    }
}
