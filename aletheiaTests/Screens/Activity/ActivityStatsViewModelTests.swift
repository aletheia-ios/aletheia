//
//  ActivityStatsViewModelTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import GRDB
import Tagged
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
    func visibility() async throws {
        let client = try DatabaseClient(inMemory: ())
        let now = Date.now
        let (plain, blurred, hidden) = try await client.writer.write { db in
            let plain = try Seed.series(title: "Plain", in: db)
            let blurred = try Seed.series(title: "Blurred", in: db)
            let hidden = try Seed.series(title: "Hidden", in: db)
            for (series, visibility) in [(blurred, Visibility.blurred), (hidden, .hidden)] {
                var collection = try Seed.collection(series.id!.rawValue.description, in: db)
                collection.activityVisibility = visibility
                try collection.update(db)
                try Seed.member(series, of: collection, in: db)
            }
            for (offset, series) in [plain, blurred, hidden].enumerated() {
                let begin = now.addingTimeInterval(-Double(offset + 1) * 86_400)
                var session = ReadingSessionRecord(
                    seriesId: series.id!, seriesTitle: "", pagesRead: 10, chaptersRead: 1,
                    startedDate: begin, endedDate: begin.addingTimeInterval(600))
                try session.insert(db)
                var event = ReadingEventRecord(
                    kind: .chapterCompleted, seriesId: series.id!, seriesTitle: "", chapterNumber: 1,
                    occurredDate: begin)
                try event.insert(db)
            }
            return (plain, blurred, hidden)
        }
        let vm = StatsViewModel(database: client)

        vm.observe()

        #expect(await eventually { vm.snapshot != nil })
        let snapshot = try #require(vm.snapshot)
        #expect(snapshot.chaptersAllTime == 2)
        #expect(snapshot.secondsAllTime == 1_200)
        #expect(snapshot.pagesAllTime == 20)
        #expect(snapshot.longestRun == 2)
        #expect(Set(snapshot.recent.map(\.seriesId)) == [plain.id!.rawValue, blurred.id!.rawValue])
        #expect(snapshot.blurred == [blurred.id!.rawValue])
        #expect(!snapshot.recent.contains { $0.seriesId == hidden.id!.rawValue })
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
