//
//  SourceState.swift
//  aletheia
//
//  Created by Angelo Carasig on 6/9/2026.
//

import SwiftUI

enum SourceState: Hashable, Sendable, CaseIterable {
    case available
    case unconfigured
    case obsolete
    case disabled
    case disconnected

    var title: String {
        switch self {
        case .available: "Available"
        case .unconfigured: "Unconfigured"
        case .obsolete: "Obsolete"
        case .disabled: "Disabled"
        case .disconnected: "Disconnected"
        }
    }

    var tone: Palette.Tone {
        switch self {
        case .available: .success
        case .unconfigured: .brand
        case .obsolete: .warning
        case .disabled, .disconnected: .neutral
        }
    }

    var isNotable: Bool { self != .available }
}

extension SourceState {
    init(record: SourceRecord, source: Source?, obsolete: Bool) {
        if !record.installed || source == nil {
            self = .disconnected
        } else if record.disabled {
            self = .disabled
        } else if source?.missingSettings.isEmpty == false {
            self = .unconfigured
        } else if obsolete {
            self = .obsolete
        } else {
            self = .available
        }
    }
}
