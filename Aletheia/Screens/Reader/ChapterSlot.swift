//
//  ChapterSlot.swift
//  Aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import Foundation
import GRDB
import SwiftUI
import Tagged

struct ChapterSlot: Identifiable, Hashable, Sendable {
    let number: Double
    let options: [Option]

    var id: Double { number }

    var best: Option { options[0] }

    var chapter: ReaderChapter.ID { best.id.rawValue }

    var progress: Double {
        options.map(\.progress).max() ?? 0
    }

    var finished: Bool { progress >= 1 }

    var started: Bool { progress > 0 && progress < 1 }

    var hasAlternatives: Bool { options.count > 1 }

    var origins: [Option] {
        var result: [Option] = []
        for option in options where !result.contains(where: { $0.originId == option.originId }) {
            result.append(option)
        }
        return result
    }

    struct Option: Identifiable, Hashable, Sendable {
        let id: ChapterRecord.ID
        let originId: OriginRecord.ID
        let title: String
        let scanlator: String
        let language: LanguageCode
        let publishedDate: Date
        let progress: Double

        let downloaded: Bool

        let chapterSlug: String
        let seriesSlug: String

        let sourceSlug: String?
        let sourceName: String?
        let sourceIcon: URL?
        let sourceList: URL?

        var displayName: String { sourceName ?? "Unavailable Source" }

        var displayedListHost: String? {
            #if DEBUG
                if DemoSources.shared != nil {
                    // Demo-seeded list hosts end in .example and are safe to show; real hosts never reach screenshots.
                    guard let host = sourceList?.host(), host.hasSuffix(".example") else {
                        return nil
                    }
                    return host
                }
            #endif
            return sourceList?.host()
        }
    }
}

// MARK: - Building

extension ChapterSlot {
    struct Row: Decodable, FetchableRecord, Sendable {
        let id: Int64
        let originId: Int64
        let number: Double
        let title: String
        let scanlator: String
        let language: LanguageCode
        let publishedDate: Date
        let progress: Double
        let path: String?
        let slug: String
        let originSlug: String
        let sourceSlug: String?
        let sourceName: String?
        var sourceList: URL? = nil
    }

    static func group(_ rows: [Row], icon: (String) -> URL?) -> [ChapterSlot] {
        var slots: [ChapterSlot] = []
        var current: (number: Double, options: [Option])?

        for row in rows {
            let option = Option(
                id: ChapterRecord.ID(rawValue: row.id),
                originId: OriginRecord.ID(rawValue: row.originId),
                title: row.title,
                scanlator: row.scanlator,
                language: row.language,
                publishedDate: row.publishedDate,
                progress: row.progress,
                downloaded: row.path != nil,
                chapterSlug: row.slug,
                seriesSlug: row.originSlug,
                sourceSlug: row.sourceSlug,
                sourceName: row.sourceName,
                sourceIcon: row.sourceSlug.flatMap(icon),
                sourceList: row.sourceList
            )

            if var open = current, open.number == row.number {
                open.options.append(option)
                current = open
            } else {
                if let open = current {
                    slots.append(ChapterSlot(number: open.number, options: open.options))
                }
                current = (row.number, [option])
            }
        }

        if let open = current {
            slots.append(ChapterSlot(number: open.number, options: open.options))
        }

        return slots
    }
}

extension ChapterSlot.Option {
    var peer: OriginMarker.Peer<OriginRecord.ID> {
        OriginMarker.Peer(
            id: originId,
            name: displayName,
            sourceSlug: sourceSlug,
            seriesSlug: seriesSlug,
            listHost: displayedListHost
        )
    }
}

extension ChapterSlot {
    var captions: [OriginRecord.ID: String] {
        OriginMarker.markers(origins.map(\.peer))
    }
}
