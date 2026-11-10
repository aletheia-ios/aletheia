//
//  TrackerCredential.swift
//  Aletheia
//
//  Created by Angelo Carasig on 10/8/2026.
//

import Foundation

struct TrackerCredential: Sendable, Codable, Equatable {
    var accessToken: String
    var refreshToken: String?
    var expiresDate: Date?

    var username: String
    var avatar: URL?
    var scoreFormat: ScoreFormat
    var stats: TrackerStats?

    var issuedDate: Date = .now

    func isValid(skew: TimeInterval = 300, now: Date = .now) -> Bool {
        guard let expiresDate else { return true }
        return now < expiresDate.addingTimeInterval(-skew)
    }

    var isRefreshable: Bool {
        refreshToken != nil
    }

    var needsReauthentication: Bool {
        !isValid() && !isRefreshable
    }

    func apply(to request: inout URLRequest) {
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
    }
}

// MARK: - Expiry

extension TrackerCredential {
    static func expiry(inJWT token: String) -> Date? {
        let segments = token.split(separator: ".")
        guard segments.count == 3 else { return nil }

        var payload = String(segments[1])
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        payload += String(repeating: "=", count: (4 - payload.count % 4) % 4)

        guard
            let data = Data(base64Encoded: payload),
            let claims = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let exp = claims["exp"] as? TimeInterval
        else { return nil }

        return Date(timeIntervalSince1970: exp)
    }
}
