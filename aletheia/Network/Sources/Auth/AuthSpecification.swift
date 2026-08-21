//
//  AuthSpecification.swift
//  aletheia
//
//  Created by Angelo Carasig on 4/8/2026.
//

import Foundation

enum AuthRequirement: Sendable, Codable, Hashable {
    case cookie(name: String, optional: Bool = false)
    case meta(name: String, header: String)
}

struct AuthSpecification: Sendable {
    let requirements: [AuthRequirement]
    let challengeURL: URL
    let userAgent: String?
    let maneuver: String
    let interactive: Bool

    var pinChallengeURL: Bool = false

    func targeting(_ url: URL?) -> AuthSpecification {
        guard !pinChallengeURL, let url, url.host() == challengeURL.host() else { return self }

        return AuthSpecification(
            requirements: requirements,
            challengeURL: url,
            userAgent: userAgent,
            maneuver: maneuver,
            interactive: interactive
        )
    }
}
