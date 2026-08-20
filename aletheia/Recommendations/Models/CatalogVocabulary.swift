//
//  RegisterAxis.swift
//  aletheia
//
//  Created by Angelo Carasig on 14/8/2026.
//

import Foundation

enum RegisterAxis: Int, Sendable, Codable, CaseIterable {
    case general = 0
    case boysLove = 1
    case girlsLove = 2
}

enum CatalogFormat: Int, Sendable, Codable, CaseIterable {
    case manga = 0
    case manhwa = 1
    case manhua = 2
    case oel = 3
    case novel = 4
    case other = 5

    static let comics: Set<CatalogFormat> = [.manga, .manhwa, .manhua, .oel]
}

enum ContentCeiling: Int, Sendable {
    case safe = 0
    case suggestive = 1
    case erotica = 2
    case pornographic = 3

    init(_ classification: Classification) {
        switch classification {
        case .Safe: self = .safe
        case .Suggestive: self = .suggestive
        case .Explicit: self = .pornographic
        case .Unknown: self = .safe
        }
    }

    var classification: Classification {
        switch self {
        case .safe: .Safe
        case .suggestive: .Suggestive
        case .erotica, .pornographic: .Explicit
        }
    }
}

enum CatalogStatus: Int, Sendable {
    case unknown = 0
    case releasing = 1
    case completed = 2
    case hiatus = 3
    case cancelled = 4
    case upcoming = 5

    var publication: Publication {
        switch self {
        case .releasing: .Ongoing
        case .completed: .Completed
        case .hiatus: .Hiatus
        case .cancelled: .Cancelled
        case .unknown, .upcoming: .Unknown
        }
    }
}
