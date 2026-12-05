//
//  EntryViewScaleTests.swift
//  Tests
//
//  Created by Angelo Carasig on 16/10/2026.
//

import Foundation
import GRDB
import Testing

@testable import Aletheia

@Suite(
    "EntryView at scale", .serialized,
    .disabled(if: ProcessInfo.processInfo.environment["CI"] != nil, "runs locally, not in CI"))
struct EntryViewScaleTests {
    private enum Scale {
        static let series = 374
        static let factor = 5
        static let origins = 2
        static let chapters = 70
        static let downloadedEvery = 10
        static let samples = 5
        static let addedLimit = 12
        static let linearSlack = 2.0
        static let flatSlack = 2.5
    }

    private struct Timing {
        let added: Duration
        let library: Duration
        let downloads: Duration
    }

    private func library(series count: Int) throws -> DatabaseClient {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let source = try Seed.source(in: db)
            let group = try ScanlatorRecord.findOrCreate(
                ScanlatorRecord(id: nil, name: "Group"), in: db)

            for index in 0..<count {
                let series = try Seed.series(
                    title: "Series \(index)",
                    configure: { $0.addedDate = Date(timeIntervalSince1970: Double(index) * 3600) },
                    in: db)

                for slot in 0..<Scale.origins {
                    let origin = try Seed.origin(
                        "s\(index)-o\(slot)", series: series, source: source, priority: slot, in: db
                    )

                    for number in 0..<Scale.chapters {
                        var chapter = ChapterRecord(
                            id: nil, originId: origin.id!, scanlatorId: group.id!,
                            slug: "\(origin.slug)-\(number)", title: "", number: Double(number),
                            publishedDate: .now, language: .english,
                            progress: number < Scale.chapters / 2 ? 1 : 0, lastReadDate: nil,
                            url: Seed.url,
                            path: number % Scale.downloadedEvery == 0 ? "chapter-\(number)" : nil)
                        try chapter.insert(db)
                    }
                }
            }
        }
        return client
    }

    private func median(_ body: () throws -> Void) rethrows -> Duration {
        let clock = ContinuousClock()
        var samples: [Duration] = []
        for _ in 0..<Scale.samples {
            samples.append(try clock.measure(body))
        }
        return samples.sorted()[samples.count / 2]
    }

    private func time(_ client: DatabaseClient) throws -> Timing {
        try client.reader.read { db in
            Timing(
                added: try median {
                    _ = try HomeViewModel.recentlyAdded(excluding: [], limit: Scale.addedLimit)
                        .fetchAll(db)
                },
                library: try median {
                    _ =
                        try EntryView
                        .filter(EntryView.Columns.inLibrary == true)
                        .order(EntryView.Columns.addedDate.desc)
                        .fetchAll(db)
                },
                downloads: try median {
                    _ = try String.fetchAll(
                        db,
                        ChapterRecord.select(ChapterRecord.Columns.path)
                            .filter(ChapterRecord.Columns.path != nil))
                }
            )
        }
    }

    @Test
    func scaling() throws {
        let small = try library(series: Scale.series)
        let large = try library(series: Scale.series * Scale.factor)

        let base = try time(small)
        let scaled = try time(large)

        let ratio = { (a: Duration, b: Duration) in (b / a) }
        let growth = Double(Scale.factor)
        Attachment.record(
            """
            series        \(Scale.series) -> \(Scale.series * Scale.factor)
            recently added \(base.added) -> \(scaled.added) (x\(ratio(base.added, scaled.added)))
            library list   \(base.library) -> \(scaled.library) (x\(ratio(base.library, scaled.library)))
            downloads      \(base.downloads) -> \(scaled.downloads) (x\(ratio(base.downloads, scaled.downloads)))
            """,
            named: "scaling.txt")

        #expect(ratio(base.added, scaled.added) < Scale.flatSlack)
        #expect(ratio(base.library, scaled.library) < growth * Scale.linearSlack)
        #expect(ratio(base.downloads, scaled.downloads) < growth * Scale.linearSlack)
    }
}
