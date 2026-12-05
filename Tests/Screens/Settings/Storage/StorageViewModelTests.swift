//
//  StorageViewModelTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Testing

@testable import Aletheia

@MainActor
@Suite("StorageViewModel")
struct StorageViewModelTests {

    @Test
    func foldersAreDistinct() {
        let folders = StorageViewModel.Folder.allCases

        #expect(Set(folders.map(\.title)).count == folders.count)
        #expect(folders.allSatisfy { !$0.detail.isEmpty })
    }
}
