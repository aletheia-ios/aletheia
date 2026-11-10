//
//  AuthenticatingSource.swift
//  Aletheia
//
//  Created by Angelo Carasig on 5/8/2026.
//

import Foundation

protocol AuthenticatingSource: SourceService {
    var specification: AuthSpecification { get }
    var requester: AuthRequester { get }
}

extension AuthenticatingSource {
    func fetch(_ url: URL, headers: [String: String]? = nil) async throws -> Data {
        var request = URLRequest(url: url)
        for (key, value) in headers ?? [:] {
            request.setValue(value, forHTTPHeaderField: key)
        }
        let (data, _) = try await requester.send(request, for: self)
        return data
    }

    func isChallenge(response: HTTPURLResponse, body: Data) async -> Bool {
        isCloudflareChallenge(response: response, body: body)
    }

    func isCloudflareChallenge(response: HTTPURLResponse, body: Data) -> Bool {
        challengeSignal(response: response, body: body) != nil
    }

    func challengeSignal(response: HTTPURLResponse, body: Data) -> String? {
        if response.value(forHTTPHeaderField: "cf-mitigated")?.lowercased() == "challenge" {
            return "cf-mitigated"
        }

        if let html = String(data: body, encoding: .utf8) {
            let markers = [
                "__cf_chl", "cf-browser-verification", "challenge-platform/h/", "Just a moment",
            ]
            if let marker = markers.first(where: html.contains) {
                return "body:\(marker)"
            }
        }

        if response.statusCode == 403 || response.statusCode == 503,
            response.value(forHTTPHeaderField: "Server")?.lowercased().contains("cloudflare")
                == true
        {
            return "status:\(response.statusCode)"
        }

        return nil
    }
}
