//
//  AutoBackupInterval.swift
//  aletheia
//
//  Created by Angelo Carasig on 4/9/2026.
//

import Foundation

enum AutoBackupInterval: String, CaseIterable, Identifiable {
    case off
    case daily
    case weekly
    case monthly

    var id: String { rawValue }

    var label: String {
        switch self {
        case .off: "Off"
        case .daily: "Day"
        case .weekly: "Week"
        case .monthly: "Month"
        }
    }

    var step: (component: Calendar.Component, value: Int)? {
        switch self {
        case .off: nil
        case .daily: (.day, 1)
        case .weekly: (.weekOfYear, 1)
        case .monthly: (.month, 1)
        }
    }
}
