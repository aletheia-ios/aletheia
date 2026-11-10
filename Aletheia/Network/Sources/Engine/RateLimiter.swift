//
//  RateLimiter.swift
//  Aletheia
//
//  Created by Angelo Carasig on 5/9/2026.
//

import Foundation

actor RateLimiter {
    private let limit: RateLimit
    private var stamps: [Date] = []

    init(limit: RateLimit) {
        self.limit = limit
    }

    func acquire() async {
        while true {
            let cutoff = Date().addingTimeInterval(-limit.per)
            stamps.removeAll { $0 < cutoff }

            guard stamps.count >= limit.requests, let oldest = stamps.first else {
                stamps.append(Date())
                return
            }

            let wait = limit.per - Date().timeIntervalSince(oldest)
            guard wait > 0 else { continue }
            try? await Task.sleep(for: .seconds(wait))
        }
    }
}
