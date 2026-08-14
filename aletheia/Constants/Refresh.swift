//
//  Refresh.swift
//  aletheia
//
//  Created by Angelo Carasig on 11/8/2026.
//

import Foundation

extension Constants {
    enum Refresh {
        static let staleAfter: TimeInterval = 3 * 24 * 60 * 60

        static let automaticInterval: TimeInterval = 12 * 60 * 60
    }
}
