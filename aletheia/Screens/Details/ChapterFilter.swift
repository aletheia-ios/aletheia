//
//  ChapterFilter.swift
//  aletheia
//
//  Created by Angelo Carasig on 29/8/2026.
//

import Foundation

struct ChapterFilter: Equatable {
    var readStates: Set<ChapterReadState> = []
    var downloads: Set<ChapterDownloadState> = []

    var isActive: Bool { count > 0 }

    var count: Int { readStates.count + downloads.count }

    mutating func clear() {
        readStates = []
        downloads = []
    }

    func matches(_ row: DetailsComposer.Chapters.Row) -> Bool {
        let read = readStates.isEmpty || readStates.contains { $0.matches(row) }
        let stored = downloads.isEmpty || downloads.contains { $0.matches(row) }
        return read && stored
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
