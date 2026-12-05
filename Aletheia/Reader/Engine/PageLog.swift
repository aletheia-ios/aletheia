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
            let problems =
                (count[.failed] ?? 0) + (count[.abandoned] ?? 0) + (count[.oversized] ?? 0)
            let unlogged = problems - (detailed[chapter] ?? 0)
            let tail = unlogged > 0 ? ", \(unlogged) not logged individually" : ""
            return "chapter \(chapter) pages - \(listed.joined(separator: ", "))\(tail)"
        }
    }

    func flushToLog() {
        for line in flush() {
            AppLog.shared.log("\(line)", category: .reader)
        }
    }

    func report(_ event: PageCell.Event, for page: ReaderPage) {
        let subject = Self.subject(of: page)
        switch event {
        case .failed(let error):
            guard record(.failed, in: page.chapter) else { return }
            AppLog.shared.log("\(subject) failed - \(error)", category: .reader)
        case .oversized(let pixels):
            guard record(.oversized, in: page.chapter) else { return }
            AppLog.shared.log(
                "\(subject) decoded \(Int(pixels.width))x\(Int(pixels.height)), past the \(Int(PageDownsampler.texture)) texture limit",
                level: .warning, category: .reader)
        case .reloaded:
            _ = record(.reloaded, in: page.chapter)
        }
    }

    func abandoned(_ page: ReaderPage, shown: (seconds: TimeInterval, outcome: PageCell.Outcome)) {
        guard shown.seconds >= Self.abandonFloor,
            shown.outcome != .loaded, shown.outcome != .failed,
            record(.abandoned, in: page.chapter)
        else { return }

        AppLog.shared.log(
            "\(Self.subject(of: page)) left the screen without loading - on screen \(String(format: "%.1f", shown.seconds))s, last state \(shown.outcome.rawValue)",
            level: .warning, category: .reader)
    }

    private static func subject(of page: ReaderPage) -> String {
        "chapter \(page.chapter) page \(page.index + 1)"
    }
}
