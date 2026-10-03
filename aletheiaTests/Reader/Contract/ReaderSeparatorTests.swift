//
//  ReaderSeparatorTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Testing
@testable import aletheia

@Suite("ReaderSeparatorModel.Gap")
struct ReaderSeparatorGapTests {

    @Test(arguments: [(1.0, 2.0), (1.0, 2.5), (1.5, 2.0), (1.0, 1.0), (4.0, 1.0)])
    func noGap(previous: Double, next: Double) {
        let gap = ReaderSeparatorModel.Gap.between(previous, next)

        #expect(gap == nil)
    }

    @Test(arguments: [
            (1.0, 4.0, 2.0, 3.0, 2),
            (1.5, 3.0, 2.0, 2.0, 1),
            (1.0, 3.5, 2.0, 2.0, 1),
            (0.0, 10.0, 1.0, 9.0, 9),
        ])
    func gap(previous: Double, next: Double, from: Double, to: Double, count: Int) throws {
        let gap = try #require(ReaderSeparatorModel.Gap.between(previous, next))

        #expect(gap == ReaderSeparatorModel.Gap(from: from, to: to, count: count))
    }
}
