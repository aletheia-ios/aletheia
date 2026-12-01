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
        failures[chapter] = .loading(chapter, stage: "preload", error: error)
    }
}
