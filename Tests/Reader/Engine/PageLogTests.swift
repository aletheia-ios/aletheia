//
//  PageLogTests.swift
//  Tests
//
//  Created by Angelo Carasig on 8/10/2026.
//

import Testing

@testable import Aletheia

@MainActor
@Suite("PageLog")
struct PageLogTests {

    @Test
    func capsDetail() {
        let log = PageLog()

        let detailed = (0..<25).map { _ in log.record(.failed, in: 7) }

        #expect(detailed.filter { $0 }.count == PageLog.detailLimit)
        #expect(detailed.prefix(PageLog.detailLimit).allSatisfy { $0 })
    }

    @Test
    func capsPerChapter() {
        let log = PageLog()
        for _ in 0..<PageLog.detailLimit { _ = log.record(.failed, in: 7) }

        let detailed = log.record(.abandoned, in: 8)

        #expect(detailed)
    }

    @Test
    func countsReloads() {
        let log = PageLog()

        let detailed = log.record(.reloaded, in: 7)

        #expect(!detailed)
        #expect(log.flush() == ["chapter 7 pages - 1 reloaded"])
    }

    @Test
    func summarises() {
        let log = PageLog()
        for _ in 0..<12 { _ = log.record(.failed, in: 9) }
        _ = log.record(.abandoned, in: 9)
        _ = log.record(.oversized, in: 3)

        let lines = log.flush()

        #expect(
            lines == [
                "chapter 3 pages - 1 too large",
                "chapter 9 pages - 12 failed, 1 left the screen without loading, 3 not logged individually",
            ])
        #expect(log.flush().isEmpty)
    }
}
