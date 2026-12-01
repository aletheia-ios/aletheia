//
//  ChapterResidency.swift
//  Aletheia
//
//  Created by Angelo Carasig on 1/12/2026.
//

import Foundation

struct ChapterResidency {
    private var resident: Set<ReaderChapter.ID> = []
    private var failures: [ReaderChapter.ID: ReaderError] = [:]

    func contains(_ chapter: ReaderChapter.ID) -> Bool {
        resident.contains(chapter)
    }

    func failure(of chapter: ReaderChapter.ID) -> ReaderError? {
        failures[chapter]
    }

    mutating func insert(_ chapter: ReaderChapter.ID) {
        resident.insert(chapter)
    }

    mutating func remove(_ chapter: ReaderChapter.ID) {
        resident.remove(chapter)
    }

    mutating func removeAll() {
        resident = []
    }

    mutating func land(_ chapter: ReaderChapter.ID) {
        resident.insert(chapter)
        failures[chapter] = nil
    }

    mutating func clearFailure(_ chapter: ReaderChapter.ID) {
        failures[chapter] = nil
    }

    mutating func fail(_ chapter: ReaderChapter.ID, _ error: Error) {
        failures[chapter] = Self.failure(error, loading: chapter, as: "preload")
    }

    static func failure(_ error: Error, loading chapter: ReaderChapter.ID, as stage: String) -> ReaderError {
        AppLog.shared.log("chapter \(chapter) \(stage) failed - \(error)", category: .reader)
        return reason(from: error, chapter: chapter)
    }

    private static func reason(from error: Error, chapter: ReaderChapter.ID) -> ReaderError {
        if let error = error as? ReaderError { return error }
        if let error = error as? NetworkError, case .offline = error { return .offline(chapter) }
        return .fetchFailed(chapter, reason: Failure(error, fallback: "Something went wrong loading this chapter.").sentence)
    }
}
