//
//  PageLog.swift
//  Aletheia
//
//  Created by Angelo Carasig on 8/10/2026.
//

import Foundation

@MainActor
final class PageLog {
    enum Problem: Hashable {
        case failed
        case abandoned
        case oversized
        case reloaded
    }

    static let detailLimit = 10
    static let abandonFloor: TimeInterval = 2

    private var counts: [ReaderChapter.ID: [Problem: Int]] = [:]
    private var detailed: [ReaderChapter.ID: Int] = [:]

    func record(_ problem: Problem, in chapter: ReaderChapter.ID) -> Bool {
        counts[chapter, default: [:]][problem, default: 0] += 1
        guard problem != .reloaded else { return false }
        let shown = detailed[chapter, default: 0]
        guard shown < Self.detailLimit else { return false }
        detailed[chapter] = shown + 1
        return true
    }

    func flush() -> [String] {
        defer {
            counts = [:]
            detailed = [:]
        }
        return counts.keys.sorted().map { chapter in
            let count = counts[chapter] ?? [:]
            let parts: [(Problem, String)] = [
                (.failed, "failed"), (.abandoned, "left the screen without loading"),
                (.oversized, "too large"), (.reloaded, "reloaded"),
            ]
            let listed = parts.compactMap { problem, label in
                count[problem].map { "\($0) \(label)" }
            }
            let problems = (count[.failed] ?? 0) + (count[.abandoned] ?? 0) + (count[.oversized] ?? 0)
            let unlogged = problems - (detailed[chapter] ?? 0)
            let tail = unlogged > 0 ? ", \(unlogged) not logged individually" : ""
            return "chapter \(chapter) pages - \(listed.joined(separator: ", "))\(tail)"
        }
    }
}
