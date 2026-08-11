//
//  Trackers.swift
//  aletheia
//
//  Created by Angelo Carasig on 10/8/2026.
//

import Foundation

extension Constants {
    enum Trackers {
        static let anilistClientId = "48245"
        static let malClientId = "0d027f8f881f16cf799509ba11ca4cf4"

        static let scheme = "aletheia"
        static let anilistRedirect = "aletheia://anilist-auth"
        static let malRedirect = "aletheia://mal-auth"

        static let anilistAPI = URL(string: "https://graphql.anilist.co")!
        static let anilistAuthorize = URL(string: "https://anilist.co/api/v2/oauth/authorize")!

        static let malAPI = URL(string: "https://api.myanimelist.net/v2")!
        static let malAuthorize = URL(string: "https://myanimelist.net/v1/oauth2/authorize")!
        static let malToken = URL(string: "https://myanimelist.net/v1/oauth2/token")!

        static let userAgent = "aletheia/1.0 (moe.aletheia)"

        static let anilistRequestsPerMinute = 25
        static let malRequestSpacing: Duration = .milliseconds(1000)
    }
}
