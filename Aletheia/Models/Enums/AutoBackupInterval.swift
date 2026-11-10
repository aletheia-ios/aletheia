//
//  AutoBackupInterval.swift
//  Aletheia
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
        case .daily: "Every Day"
        case .weekly: "Every Week"
        case .monthly: "Every Month"
        }
    }

    var progressStep: Calendar.Component? {
        switch self {
        case .off, .monthly: nil
        case .daily: .hour
        case .weekly: .day
        }
    }

    var unit: String {
        switch self {
        case .off: ""
        case .daily: "day"
        case .weekly: "week"
        case .monthly: "month"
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
