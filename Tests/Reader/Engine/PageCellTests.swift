//
//  PageCellTests.swift
//  Tests
//
//  Created by Angelo Carasig on 24/9/2026.
//

import CoreGraphics
import Foundation
import Kingfisher
import Testing

@testable import Aletheia

@MainActor
@Suite("PageCell")
struct PageCellTests {

    @Test
    func reportsTimeOnScreen() {
        let cell = PageCell(frame: .zero)
        cell.appeared()

        let first = cell.disappeared()
        let second = cell.disappeared()

        #expect(first?.outcome == .idle)
        #expect((first?.seconds ?? -1) >= 0)
        #expect(second == nil)
    }

    @Test
    func supersededIgnored() throws {
        let url = try #require(URL(string: "https://example.com/7.jpg"))
        let error = KingfisherError.imageSettingError(
            reason: .notCurrentSourceTask(result: nil, error: nil, source: .network(url)))

        let response = PageImageLoader.response(to: error, refreshed: false)

        #expect(response == .superseded)
    }

    @Test
    func missingCacheRefetches() {
        let error = KingfisherError.cacheError(reason: .imageNotExisting(key: "7"))

        let first = PageImageLoader.response(to: error, refreshed: false)
        let second = PageImageLoader.response(to: error, refreshed: true)

        #expect(first == .refetch)
        #expect(second == .fail)
    }

    @Test
    func otherFails() {
        let response = PageImageLoader.response(
            to: .imageSettingError(reason: .emptySource), refreshed: false)

        #expect(response == .fail)
    }
}
