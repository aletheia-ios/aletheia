//
//  TrackerDTOs.swift
//  aletheia
//
//  Created by Angelo Carasig on 10/8/2026.
//

import Foundation

struct TrackerViewer: Sendable, Equatable {
    let name: String
    var avatar: URL?
    var scoreFormat: ScoreFormat = .point10
    var stats: TrackerStats?
}

struct TrackerStats: Codable, Sendable, Equatable {
    var series: Int?
    var chapters: Int?
    var meanScore: Double?
}

extension TrackerStats {
    init(_ entries: [TrackerListEntry]) {
        let scores = entries.compactMap(\.score)
        self.init(
            series: entries.count,
            chapters: entries.reduce(0) { $0 + $1.progress },
            meanScore: scores.isEmpty ? nil : Double(scores.reduce(0, +)) / Double(scores.count)
        )
    }
}

struct TrackerCandidate: Sendable, Hashable, Identifiable {
    let id: Int64
    let title: String
    var cover: URL?
    var year: Int?
    var totalChapters: Int?
    var status: Publication = .Unknown
    var adult: Bool = false
    var authors: String?
    var synopsis: String?
    var format: String?

    var isNovel: Bool {
        format?.localizedCaseInsensitiveContains("novel") ?? false
    }
}

struct TrackerEntry: Sendable, Equatable {
    let remoteId: Int64
    let title: String
    var totalChapters: Int?
    var cover: URL?
    var year: Int?
    var authors: String?
    var synopsis: String?
    var format: String?
    var publication: Publication = .Unknown
    var adult: Bool = false

    var titles: [String] = []
    var covers: [URL] = []
    var tags: [String] = []
    var classification: Classification = .Unknown

    var entryId: Int64?
    var status: Status?
    var progress: Int = 0
    var score: Int?

    var isListed: Bool { entryId != nil || status != nil }

    var candidate: TrackerCandidate {
        TrackerCandidate(
            id: remoteId,
            title: title,
            cover: cover,
            year: year,
            totalChapters: totalChapters,
            status: publication,
            adult: adult,
            authors: authors,
            synopsis: synopsis,
            format: format
        )
    }
}

struct TrackerListEntry: Sendable, Equatable {
    let remoteId: Int64
    let title: String
    var cover: URL?
    var totalChapters: Int?
    var progress: Int = 0
    var status: String?
    var adult: Bool = false
    var score: Int?
}

struct TrackerUpdate: Sendable, Equatable {
    let remoteId: Int64
    var entryId: Int64?
    var progress: Int?
    var status: Status?
    var score: Int?
    var startDate: Date?
}
