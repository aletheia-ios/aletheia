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

    func url(for remoteId: Int64) -> URL? {
        switch self {
        case .anilist: URL(string: "https://anilist.co/manga/\(remoteId)")
        case .myAnimeList: URL(string: "https://myanimelist.net/manga/\(remoteId)")
        }
    }

    var fixedScoreFormat: ScoreFormat? {
        switch self {
        case .anilist: nil
        case .myAnimeList: .point10
        }
    }
}
