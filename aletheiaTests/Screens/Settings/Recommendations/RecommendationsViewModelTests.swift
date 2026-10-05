//
//  RecommendationsViewModelTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Testing
@testable import aletheia

@MainActor
@Suite("RecommendationsViewModel")
struct RecommendationsViewModelTests {

    @Test
    func freshState() {
        let vm = RecommendationsViewModel()

        let states = RecommendationModelOption.all.map {
            (vm.isDownloaded($0), vm.isDownloading($0), vm.isSelected($0))
        }

        #expect(states.allSatisfy { !$0.0 && !$0.1 && !$0.2 })
        #expect(!vm.isBusy)
    }

    @Test
    func actionsNeedService() throws {
        let vm = RecommendationsViewModel()
        let option = try #require(RecommendationModelOption.all.first)

        vm.download(option)
        vm.select(option)
        vm.remove(option)

        #expect(!vm.isBusy)
        #expect(vm.states.isEmpty)
    }

    @Test
    func operationLabels() {
        let labels = [RecommendationsViewModel.Operation.downloading, .installing, .removing].map(\.label)

        #expect(labels == ["Downloading", "Installing", "Removing"])
    }
}
