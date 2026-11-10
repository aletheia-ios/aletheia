//
//  Network.swift
//  Aletheia
//
//  Created by Angelo Carasig on 5/8/2026.
//

import Foundation

extension Constants {
    enum Network {
        static let userAgent =
            "Mozilla/5.0 (iPhone; CPU iPhone OS 18_7_8 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Mobile/15E148 Safari/604.1"

        static let defaultHeaders = ["User-Agent": userAgent]

        static let timeout: TimeInterval = 30
        static let pingTimeout: Duration = .milliseconds(1500)

        static let resourceTimeout: TimeInterval = 120

        static let requestsPerHost = 3

        static let requestsPerHostOverrides: [String: Int] = [
            "clients5.google.com": 1,
            "oneshot-free.www.deepl.com": 1,
        ]

        static let connectionsPerHost = 6

        static let transferTimeout: TimeInterval = 6 * 60 * 60
    }
}
