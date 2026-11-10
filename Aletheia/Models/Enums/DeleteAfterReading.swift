//
//  DeleteAfterReading.swift
//  Aletheia
//
//  Created by Angelo Carasig on 20/10/2026.
//

import Foundation

enum DeleteAfterReading: String, CaseIterable, Identifiable {
    case off
    case rightAway
    case keepLast
    case keepLastTwo

    var id: String { rawValue }

    var label: String {
        switch self {
        case .off: "Off"
        case .rightAway: "Right Away"
        case .keepLast: "Keep Last Read"
        case .keepLastTwo: "Keep Last 2 Read"
        }
    }

    var detail: String {
        switch self {
        case .off: "Downloads stay until you delete them"
        case .rightAway: "A chapter you finish is deleted when you close the reader"
        case .keepLast: "Finishing a chapter deletes the one before it"
        case .keepLastTwo: "Finishing a chapter deletes the one two before it"
        }
    }

    var keep: Int? {
        switch self {
        case .off: nil
        case .rightAway: 0
        case .keepLast: 1
        case .keepLastTwo: 2
        }
    }
}
