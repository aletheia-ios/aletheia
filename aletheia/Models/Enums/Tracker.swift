//
//  Tracker.swift
//  aletheia
//
//  Created by Angelo Carasig on 10/8/2026.
//

import Foundation

enum Tracker: String, Codable, Sendable, CaseIterable, Identifiable {
    case anilist
    case myAnimeList = "myanimelist"

    var id: String { rawValue }

    var name: String {
        switch self {
        case .anilist: "AniList"
        case .myAnimeList: "MyAnimeList"
        }
    }

    var icon: String {
        switch self {
        case .anilist: "AniList"
        case .myAnimeList: "MyAnimeList"
        }
    }

    var mark: String { icon + "Mark" }

    var host: String {
        switch self {
        case .anilist: "anilist.co"
        case .myAnimeList: "myanimelist.net"
        }
    }

    func url(for remoteId: Int64) -> URL? {
        URL(string: "https://\(host)/manga/\(remoteId)")
    }

    func remoteId(in text: String) -> Int64? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.contains(host) else { return nil }

        return trimmed
            .split(whereSeparator: { "/?#".contains($0) })
            .compactMap { Int64($0) }
            .first
    }

    static func remoteId(in text: String) -> (tracker: Tracker, id: Int64)? {
        for tracker in allCases {
            if let id = tracker.remoteId(in: text) { return (tracker, id) }
        }
        return nil
    }

    var fixedScoreFormat: ScoreFormat? {
        switch self {
        case .anilist: nil
        case .myAnimeList: .point10
        }
    }
}
