//
//  AssetPacks.swift
//  aletheia
//
//  Created by Angelo Carasig on 5/9/2026.
//

import Foundation

enum AssetPacks {
    static var isSupported: Bool {
        #if targetEnvironment(simulator)
            false
        #else
            true
        #endif
    }

    struct Unsupported: DescribableError {
        var errorDescription: String? { "Not Available Here" }
        var failureReason: String? {
            "Downloadable models need an App Store or TestFlight install."
        }
        var isRetryable: Bool { false }
    }
}
