//
//  ChapterFilter.swift
//  Aletheia
//
//  Created by Angelo Carasig on 29/8/2026.
//

import Foundation

import struct SwiftUI.ImageResource

struct ChapterFilter: Equatable {
    var readStates: Set<ChapterReadState> = []
    var downloads: Set<ChapterDownloadState> = []

    var sources: Set<String> = []
    var scanlators: Set<String> = []
    var languages: Set<LanguageCode> = []

    static let detachedSource = ""

    var isActive: Bool { count > 0 }

    var count: Int {
        readStates.count + downloads.count
            + sources.count + scanlators.count + languages.count
    }

    mutating func clear() {
        readStates = []
        downloads = []
        sources = []
        scanlators = []
        languages = []
    }

    func matches(_ row: DetailsComposer.Chapters.Row) -> Bool {
        let read = readStates.isEmpty || readStates.contains { $0.matches(row) }
        let stored = downloads.isEmpty || downloads.contains { $0.matches(row) }
        let source = sources.isEmpty || sources.contains(row.sourceSlug ?? Self.detachedSource)
        let scanlator = scanlators.isEmpty || scanlators.contains(row.scanlator)
        let language = languages.isEmpty || languages.contains(row.language)
        return read && stored && source && scanlator && language
    }
}

// MARK: - Options

extension ChapterFilter {
    typealias Row = DetailsComposer.Chapters.Row

    struct Option<Key: Hashable>: Identifiable, Hashable {
        let id: Key
        let name: String
        var artwork: Artwork?
        let count: Int
    }

    static func sources(in rows: [Row]) -> [Option<String>] {
        var counts: [String: (name: String, icon: URL?, count: Int)] = [:]

        for row in rows {
            let key = row.sourceSlug ?? detachedSource
            let name = row.sourceName ?? "Source removed"
            counts[key, default: (name, row.sourceIcon, 0)].count += 1
        }

        return
            counts
            .map {
                Option(
                    id: $0.key, name: $0.value.name, artwork: $0.value.icon.map { .file($0) },
                    count: $0.value.count)
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    static func scanlators(in rows: [Row]) -> [Option<String>] {
        var counts: [String: Int] = [:]
        for row in rows where !row.scanlator.isEmpty {
            counts[row.scanlator, default: 0] += 1
        }

        return
            counts
            .map { Option(id: $0.key, name: $0.key, artwork: nil, count: $0.value) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    static func languages(in rows: [Row]) -> [Option<LanguageCode>] {
        var counts: [LanguageCode: Int] = [:]
        for row in rows { counts[row.language, default: 0] += 1 }

        return
            counts
            .map { Option(id: $0.key, name: $0.key.flagWithName, artwork: nil, count: $0.value) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}

enum ChapterReadState: String, CaseIterable, Hashable {
    case unread
    case inProgress
    case finished

    var label: String {
        switch self {
        case .unread: "Unread"
        case .inProgress: "In Progress"
        case .finished: "Read"
        }
    }

    func matches(_ row: DetailsComposer.Chapters.Row) -> Bool {
        switch self {
        case .unread: row.progress <= 0
        case .inProgress: row.progress > 0 && row.progress < 1
        case .finished: row.finished
        }
    }
}

enum ChapterDownloadState: String, CaseIterable, Hashable {
    case downloaded
    case notDownloaded

    var label: String {
        switch self {
        case .downloaded: "Downloaded"
        case .notDownloaded: "Not Downloaded"
        }
    }

    func matches(_ row: DetailsComposer.Chapters.Row) -> Bool {
        switch self {
        case .downloaded: row.downloaded
        case .notDownloaded: !row.downloaded
        }
    }
}
