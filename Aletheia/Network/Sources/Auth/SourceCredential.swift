//
//  SourceCredential.swift
//  Aletheia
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

    func isValid(skew: TimeInterval = 60, now: Date = .now) -> Bool {
        guard let expiresAt else { return true }
        return now < expiresAt.addingTimeInterval(-skew)
    }

    private var cookieHeader: String {
        cookies
            .map { "\($0.key)=\($0.value)" }
            .joined(separator: "; ")
    }

    var agentHeaders: [String: String] { ["User-Agent": userAgent] }

    var requestHeaders: [String: String] {
        let session = SourceDescriptor.merged(agentHeaders, with: headers ?? [:])

        guard !cookies.isEmpty else { return session }
        return SourceDescriptor.merged(session, with: ["Cookie": cookieHeader])
    }

    func apply(to request: inout URLRequest) {
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")

        for (key, value) in headers ?? [:] {
            request.setValue(value, forHTTPHeaderField: key)
        }

        if !cookies.isEmpty {
            let merged = [request.value(forHTTPHeaderField: "Cookie"), cookieHeader]
                .compactMap { $0 }
                .joined(separator: "; ")
            request.setValue(merged, forHTTPHeaderField: "Cookie")
        }
    }
}
