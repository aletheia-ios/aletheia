//
//  ActivityStatsViewModelTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import GRDB
import Tagged
import Testing

@testable import Aletheia

@MainActor
@Suite("StatsViewModel", .timeLimit(.minutes(1)))
struct ActivityStatsViewModelTests {

    private nonisolated static let start = Date(timeIntervalSince1970: 1_577_880_000)

    @Test
    func empty() async throws {
        let client = try DatabaseClient(inMemory: ())
        let vm = StatsViewModel(database: client)

        vm.observe()

        await until { vm.snapshot != nil }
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
                kind: .chapterCompleted, seriesId: series.id!, seriesTitle: "Alpha",
                chapterNumber: 1,
                occurredDate: Self.start.addingTimeInterval(3 * 86_400))
            try event.insert(db)
        }
        let vm = StatsViewModel(database: client)

        vm.observe()

        await until { vm.snapshot != nil }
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
        let now = try #require(
            Calendar.current.date(from: DateComponents(year: 2026, month: 3, day: 10, hour: 12)))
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
                let begin = try #require(
                    Calendar.current.date(byAdding: .day, value: -(offset + 1), to: now))
                var session = ReadingSessionRecord(
                    seriesId: series.id!, seriesTitle: "", pagesRead: 10, chaptersRead: 1,
                    startedDate: begin, endedDate: begin.addingTimeInterval(600))
                try session.insert(db)
                var event = ReadingEventRecord(
                    kind: .chapterCompleted, seriesId: series.id!, seriesTitle: "",
                    chapterNumber: 1,
                    occurredDate: begin)
                try event.insert(db)
            }
            return (plain, blurred, hidden)
        }
        let vm = StatsViewModel(database: client)

        vm.observe(asOf: now)

        await until { vm.snapshot != nil }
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
    func sessionChapter() async throws {
        let client = try DatabaseClient(inMemory: ())
        let now = try #require(
            Calendar.current.date(from: DateComponents(year: 2026, month: 3, day: 10, hour: 12)))
        let (finishedSession, partialSession, unplacedSession, first, second) =
            try await client.writer.write { db in
                let series = try Seed.series(title: "Alpha", in: db)
                let origin = try Seed.origin(
                    series: series, source: try Seed.source(in: db), in: db)
                let first = try Seed.chapter(1, origin: origin, progress: 1, in: db)
                var second = try Seed.chapter(2, origin: origin, in: db)
                try Seed.chapter(3, origin: origin, in: db)

                var sessions: [ReadingSessionRecord] = []
                for offset in 1...3 {
                    let begin = try #require(
                        Calendar.current.date(byAdding: .day, value: -offset, to: now))
                    var session = ReadingSessionRecord(
                        seriesId: series.id!, seriesTitle: "Alpha", pagesRead: 5, chaptersRead: 0,
                        startedDate: begin, endedDate: begin.addingTimeInterval(600))
                    try session.insert(db)
                    sessions.append(session)
                }

                var event = ReadingEventRecord(
                    kind: .chapterCompleted, seriesId: series.id!, seriesTitle: "Alpha",
                    chapterNumber: 1,
                    occurredDate: sessions[0].startedDate.addingTimeInterval(300))
                try event.insert(db)

                second.progress = 0.4
                second.lastReadDate = sessions[1].startedDate.addingTimeInterval(300)
                try second.update(db)

                return (sessions[0], sessions[1], sessions[2], first, second)
            }
        let vm = StatsViewModel(database: client)

        vm.observe(asOf: now)

        await until { vm.snapshot != nil }
        let details = try #require(vm.snapshot?.details)
        #expect(
            details[finishedSession.id!.rawValue]?.chapter
                == .start(chapterId: first.id!, number: 1))
        #expect(
            details[partialSession.id!.rawValue]?.chapter
                == .resume(chapterId: second.id!, number: 2, progress: 0.4))
        #expect(details[unplacedSession.id!.rawValue] != nil)
        #expect(details[unplacedSession.id!.rawValue]?.chapter == nil)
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

    @Test
    func releaseEndsObservation() async throws {
        var vm: StatsViewModel? = StatsViewModel(database: try DatabaseClient(inMemory: ()))
        vm?.observe()
        let stream = try #require(vm?.stream)
        await until { [weak vm] in vm?.snapshot != nil }

        vm = nil

        await stream.value
    }
}
