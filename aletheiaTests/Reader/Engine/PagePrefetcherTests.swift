//
//  PagePrefetcherTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Testing
@testable import aletheia

@MainActor
@Suite("PagePrefetcher")
struct PagePrefetcherTests {

    @Test(arguments: [(5, 0), (7, 0), (4, 1), (2, 3), (8, 1), (10, 3)])
    func distance(index: Int, expected: Int) {
        let distance = PagePrefetcher.distance(of: index, from: 5..<8)

        #expect(distance == expected)
    }
}
