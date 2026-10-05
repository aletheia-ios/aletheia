//
//  LogViewModelTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Testing
@testable import aletheia

@MainActor
@Suite("LogViewModel")
struct LogViewModelTests {

    @Test
    func freshIsPending() {
        let vm = LogViewModel()

        let phase = vm.phase

        #expect(phase == .pending)
        #expect(vm.filterCount == 0)
        #expect(!vm.filtering)
        #expect(vm.visible.isEmpty)
    }

    @Test
    func toggle() {
        let vm = LogViewModel()

        vm.toggle(.info)

        #expect(vm.levels == [.error, .warning])
        #expect(vm.filterCount == 1)

        vm.toggle(.info)

        #expect(vm.levels == Set(LogViewModel.availableLevels))
        #expect(vm.filterCount == 0)
    }

    @Test
    func removingLastLevelResets() {
        let vm = LogViewModel()
        vm.removeFilter(.info)
        vm.removeFilter(.warning)

        vm.removeFilter(.error)

        #expect(vm.levels == Set(LogViewModel.availableLevels))
    }

    @Test
    func clearFilters() {
        let vm = LogViewModel()
        vm.toggle(.error)
        vm.category = .network
        vm.query = "timeout"

        let count = vm.filterCount

        #expect(count == 2)
        #expect(vm.filtering)

        vm.clearFilters()

        #expect(vm.filterCount == 0)
        #expect(!vm.filtering)
        #expect(vm.category == nil)
        #expect(vm.query.isEmpty)
    }

    @Test
    func queryIsNotAChip() {
        let vm = LogViewModel()

        vm.query = "x"

        #expect(vm.filterCount == 0)
        #expect(vm.filtering)
    }

    @Test
    func selectedCategoryListed() {
        let vm = LogViewModel()

        vm.category = .trackers

        #expect(vm.categories == [.trackers])
    }

    @Test
    func pauseResume() {
        let vm = LogViewModel()

        vm.pause()

        #expect(!vm.following)

        vm.resume()

        #expect(vm.following)
        #expect(vm.pendingCount == 0)
    }

    @Test
    func exportFailure() {
        let vm = LogViewModel()
        vm.exportDocument = LogDocument(text: "log")

        vm.exported(.failure(URLError(.cannotCreateFile)))

        #expect(vm.exportDocument == nil)
        #expect(vm.showingFailure)
        #expect(vm.actionFailure != nil)
    }

    @Test
    func exportCancelled() {
        let vm = LogViewModel()

        vm.exported(.failure(CancellationError()))

        #expect(!vm.showingFailure)
        #expect(vm.actionFailure == nil)
    }

    @Test
    func exportVisible() async {
        let vm = LogViewModel()

        await vm.prepareExport(visibleOnly: true)

        #expect(vm.exportDocument?.text == "")
        #expect(vm.exportName == "aletheia-visible-logs")
        #expect(vm.exporting)
    }
}
