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
    case mangaBaka = "mangabaka"

    var id: String { rawValue }

    var storesProse: Bool {
        switch self {
        case .anilist: true
        case .myAnimeList: false
        case .mangaBaka: true
        }
    }

    var name: String {
        switch self {
        case .anilist: "AniList"
        case .myAnimeList: "MyAnimeList"
        case .mangaBaka: "MangaBaka"
        }
    }

    var icon: String {
        switch self {
        case .anilist: "AniList"
        case .myAnimeList: "MyAnimeList"
        case .mangaBaka: "MangaBaka"
        }
    }

    var mark: String { icon + "Mark" }

    var host: String {
        switch self {
        case .anilist: "anilist.co"
        case .myAnimeList: "myanimelist.net"
        case .mangaBaka: "mangabaka.org"
        }
    }

    func profile(for username: String) -> URL? {
        switch self {
        case .anilist: URL(string: "https://\(host)/user")?.appending(path: username)
        case .myAnimeList: URL(string: "https://\(host)/profile")?.appending(path: username)
        case .mangaBaka: URL(string: "https://\(host)/my/library")
        }
    }

    func url(for remoteId: Int64) -> URL? {
        switch self {
        case .anilist, .myAnimeList: URL(string: "https://\(host)/manga/\(remoteId)")
        case .mangaBaka: URL(string: "https://\(host)/\(remoteId)")
        }
    }

    func remoteId(in text: String) -> Int64? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.contains(host) else { return nil }

        return
            trimmed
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
        case .mangaBaka: nil
        }
    }

    var usesPastedToken: Bool {
        switch self {
        case .anilist, .myAnimeList: false
        case .mangaBaka: true
        }
    }
}
