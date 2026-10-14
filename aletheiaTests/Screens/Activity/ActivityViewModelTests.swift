//
//  ActivityViewModelTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import GRDB
import Testing
@testable import aletheia

@MainActor
@Suite("ActivityViewModel")
struct ActivityViewModelTests {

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
        let vm = ActivityViewModel(database: client)

        vm.observe()

        #expect(await eventually { vm.snapshot != nil })
        #expect(vm.snapshot == ActivityViewModel.Snapshot(
            lastChecked: nil, downloadedChapters: 0, downloadedBytes: 0, failingSources: 0, bookmarkedPanels: 0,
            concealed: VisibilityGate.Concealed()))
    }

    @Test
    func counts() async throws {
        let client = try DatabaseClient(inMemory: ())
        let checked = Date(timeIntervalSince1970: 1_767_571_200)
        try await client.writer.write { db in
            let source = try Seed.source(in: db)
            let held = try Seed.series(in: db)
            let browsed = try Seed.series(inLibrary: false, in: db)

            var fresh = try Seed.origin("a", series: held, source: source, in: db)
            fresh.chaptersFetchedDate = checked
            try fresh.update(db)
            var failing = try Seed.origin("b", series: held, source: source, priority: 1, in: db)
            failing.fetchError = "offline"
            try failing.update(db)
            var elsewhere = try Seed.origin("c", series: browsed, source: source, in: db)
            elsewhere.chaptersFetchedDate = checked.addingTimeInterval(86_400)
            elsewhere.fetchError = "offline"
            try elsewhere.update(db)

            for index in 0..<2 {
                var panel = PanelBookmarkRecord(
                    seriesId: held.id!, seriesTitle: "Alpha", chapterNumber: 1, chapterTitle: "",
                    index: index, path: "")
                try panel.insert(db)
            }
        }
        let vm = ActivityViewModel(database: client)

        vm.observe()

        #expect(await eventually { vm.snapshot != nil })
        #expect(vm.snapshot?.lastChecked == checked)
        #expect(vm.snapshot?.failingSources == 1)
        #expect(vm.snapshot?.bookmarkedPanels == 2)
        #expect(vm.snapshot?.downloadedChapters == 0)
    }

    @Test
    func countsVisiblePanels() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            let plain = try Seed.series(in: db)
            let hidden = try Seed.series(in: db)
            var collection = try Seed.collection("Hidden", in: db)
            collection.activityVisibility = .hidden
            try collection.update(db)
            try Seed.member(hidden, of: collection, in: db)
            for series in [plain, hidden] {
                var panel = PanelBookmarkRecord(
                    seriesId: series.id!, seriesTitle: "", chapterNumber: 1, chapterTitle: "",
                    index: 0, path: "")
                try panel.insert(db)
            }
        }
        let vm = ActivityViewModel(database: client)

        vm.observe()

        #expect(await eventually { vm.snapshot != nil })
        #expect(vm.snapshot?.bookmarkedPanels == 1)
    }
}
