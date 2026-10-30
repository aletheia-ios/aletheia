//
//  AuthSpecification.swift
//  aletheia
//
//  Created by Angelo Carasig on 5/8/2026.
//

import Foundation

enum AuthRequirement: Sendable, Codable, Hashable {
    case cookie(name: String, optional: Bool = false)
    case meta(name: String, header: String)

    private enum CodingKeys: String, CodingKey {
        case cookie, optional, meta, header
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let name = try container.decodeIfPresent(String.self, forKey: .cookie) {
            self = .cookie(
                name: name,
                optional: try container.decodeIfPresent(Bool.self, forKey: .optional) ?? false)
            return
        }
        self = .meta(
            name: try container.decode(String.self, forKey: .meta),
            header: try container.decode(String.self, forKey: .header))
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .cookie(let name, let optional):
            try container.encode(name, forKey: .cookie)
            try container.encode(optional, forKey: .optional)
        case .meta(let name, let header):
            try container.encode(name, forKey: .meta)
            try container.encode(header, forKey: .header)
        }
    }
}

enum AuthWall: String, Sendable, Codable, Hashable {
    case challenge
    case login
}

struct AuthManifest: Codable, Sendable, Hashable {
    let requirements: [AuthRequirement]
    let challengeURL: String
    let userAgent: String?
    let maneuver: String
    let interactive: Bool
    let pinChallengeURL: Bool
    let wall: AuthWall

    private enum CodingKeys: String, CodingKey {
        case requirements, challengeURL, userAgent, maneuver, interactive, pinChallengeURL, wall
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        requirements = try container.decode([AuthRequirement].self, forKey: .requirements)
        challengeURL = try container.decode(String.self, forKey: .challengeURL)
        userAgent = try container.decodeIfPresent(String.self, forKey: .userAgent)
        maneuver = try container.decode(String.self, forKey: .maneuver)
        interactive = try container.decode(Bool.self, forKey: .interactive)
        pinChallengeURL =
            try container.decodeIfPresent(Bool.self, forKey: .pinChallengeURL) ?? false
        wall = try container.decodeIfPresent(AuthWall.self, forKey: .wall) ?? .challenge
    }
}

struct AuthSpecification: Sendable {
    let requirements: [AuthRequirement]
    let challengeURL: URL
    let userAgent: String?
    let maneuver: String
    let interactive: Bool
    var wall: AuthWall = .challenge
    var slug = ""

    var pinChallengeURL: Bool = false

    func targeting(_ url: URL?) -> AuthSpecification {
        guard !pinChallengeURL, let url, url.host() == challengeURL.host() else { return self }

        return AuthSpecification(
            requirements: requirements,
            challengeURL: url,
            userAgent: userAgent,
            maneuver: maneuver,
            interactive: interactive,
            wall: wall
        )
    }
}

extension AuthSpecification {
    init(manifest: AuthManifest, challengeURL: URL) {
        self.init(
            requirements: manifest.requirements,
            challengeURL: challengeURL,
            userAgent: manifest.userAgent,
            maneuver: manifest.maneuver,
            interactive: manifest.interactive,
            wall: manifest.wall,
            pinChallengeURL: manifest.pinChallengeURL
        )
    }

    var requiresNothing: Bool {
        requirements.allSatisfy {
            guard case .cookie(_, let optional) = $0 else { return false }
            return optional
        }
    }
}

extension AuthSpecification {
    struct Extraction: Equatable {
        let cookies: [String: String]
        let expiries: [Date]
    }

    func extract(from jar: [HTTPCookie], quiet: Bool = false) -> Extraction? {
        var cookies: [String: String] = [:]
        var expiries: [Date] = []

        for requirement in requirements {
            guard case .cookie(let name, let optional) = requirement else { continue }
            guard let cookie = jar.first(where: { $0.name == name }) else {
                if optional { continue }
                return nil
            }

            cookies[name] = cookie.value
            if let expiry = cookie.expiresDate { expiries.append(expiry) }
        }

        if quiet, requiresNothing, cookies.isEmpty { return nil }

        return Extraction(cookies: cookies, expiries: expiries)
    }
}
