//
//  ActivityStatsViewModelTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import GRDB
import Testing
@testable import aletheia

@MainActor
@Suite("StatsViewModel")
struct ActivityStatsViewModelTests {

    private nonisolated static let start = Date(timeIntervalSince1970: 1_577_880_000)

    private func eventually(_ condition: () throws -> Bool) async rethrows -> Bool {
        for _ in 0..<200 {
            if try condition() { return true }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return try condition()
    }

    @Test
    func empty() async throws {
        let client = try DatabaseClient(inMemory: ())
        let vm = StatsViewModel(database: client)

        vm.observe()

        #expect(await eventually { vm.snapshot != nil })
        #expect(vm.snapshot?.isEmpty == true)
        #expect(vm.snapshot?.currentRun == 0)
        #expect(vm.snapshot?.longestRun == 0)
    }

    @Test
    func totals() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            let series = try Seed.series(in: db)
            for offset in 0..<3 {
                let begin = Self.start.addingTimeInterval(Double(offset) * 86_400)
                var session = ReadingSessionRecord(
                    seriesId: series.id!, seriesTitle: "Alpha", pagesRead: 10, chaptersRead: 1,
                    startedDate: begin, endedDate: begin.addingTimeInterval(600))
                try session.insert(db)
            }
            var event = ReadingEventRecord(
                kind: .chapterCompleted, seriesId: series.id!, seriesTitle: "Alpha", chapterNumber: 1,
                occurredDate: Self.start.addingTimeInterval(3 * 86_400))
            try event.insert(db)
        }
        let vm = StatsViewModel(database: client)

        vm.observe()

        #expect(await eventually { vm.snapshot != nil })
        let snapshot = try #require(vm.snapshot)
        #expect(snapshot.chaptersAllTime == 1)
        #expect(snapshot.secondsAllTime == 1_800)
        #expect(snapshot.pagesAllTime == 30)
        #expect(snapshot.longestRun == 4)
        #expect(snapshot.currentRun == 0)
        #expect(snapshot.heat.isEmpty)
        #expect(snapshot.recent.isEmpty)
        #expect(!snapshot.isEmpty)
    }

    @Test
    func heatByMetric() {
        let snapshot = StatsViewModel.Snapshot(
            chaptersAllTime: 0, secondsAllTime: 0, pagesAllTime: 0, currentRun: 0, longestRun: 0,
            heat: [20_260_105: 40], heatChapters: [20_260_105: 2], heatStartKey: 0, recent: [])

        #expect(snapshot.heat(for: .pages) == [20_260_105: 40])
        #expect(snapshot.heat(for: .chapters) == [20_260_105: 2])
        #expect(snapshot.isEmpty)
    }
}
