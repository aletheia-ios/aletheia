//
//  SourceCredential.swift
//  aletheia
//
//  Created by Angelo Carasig on 4/8/2026.
//

import Foundation

struct SourceCredential: Sendable, Codable {
    let cookies: [String: String]
    let headers: [String: String]?
    let userAgent: String
    let expiresAt: Date?
    let capturedDate: Date?

    init(
        cookies: [String: String],
        headers: [String: String]? = nil,
        userAgent: String,
        expiresAt: Date?,
        capturedDate: Date? = Date()
    ) {
        self.cookies = cookies
        self.headers = headers
        self.userAgent = userAgent
        self.expiresAt = expiresAt
        self.capturedDate = capturedDate
    }

    func isValid(skew: TimeInterval = 60) -> Bool {
        if let capturedDate,
            Date().timeIntervalSince(capturedDate) > Constants.Network.credentialLifetime
        {
            return false
        }

        guard let expiresAt else { return true }
        return Date() < expiresAt.addingTimeInterval(-skew)
    }

    func apply(to request: inout URLRequest) {
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")

        for (key, value) in headers ?? [:] {
            request.setValue(value, forHTTPHeaderField: key)
        }

        if !cookies.isEmpty {
            let cookieHeader =
                cookies
                .map { "\($0.key)=\($0.value)" }
                .joined(separator: "; ")
            let merged = [request.value(forHTTPHeaderField: "Cookie"), cookieHeader]
                .compactMap { $0 }
                .joined(separator: "; ")
            request.setValue(merged, forHTTPHeaderField: "Cookie")
        }
    }
}
