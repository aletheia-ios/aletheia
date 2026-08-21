//
//  OrihimeDisplayManifest.swift
//  aletheia
//
//  Created by Angelo Carasig on 21/8/2026.
//

import Foundation

struct OrihimeDisplayManifest: Decodable, Sendable {
    let displayVersion: Int
    let titles: Int
    let statuses: [String]
}
