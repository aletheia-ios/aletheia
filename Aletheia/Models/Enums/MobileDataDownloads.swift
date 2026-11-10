//
//  MobileDataDownloads.swift
//  Aletheia
//
//  Created by Angelo Carasig on 20/10/2026.
//

import Foundation

enum MobileDataDownloads: String, CaseIterable, Identifiable {
    case allow
    case ask
    case wifiOnly

    var id: String { rawValue }

    var label: String {
        switch self {
        case .allow: "Always"
        case .ask: "Ask First"
        case .wifiOnly: "Wi-Fi Only"
        }
    }

    var detail: String {
        switch self {
        case .allow: "Downloads use mobile data the same as Wi-Fi"
        case .ask: "Asks before downloading on mobile data"
        case .wifiOnly: "Downloads wait for Wi-Fi, then start on their own"
        }
    }
}
