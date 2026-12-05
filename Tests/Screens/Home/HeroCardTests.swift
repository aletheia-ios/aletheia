//
//  HeroCardTests.swift
//  Tests
//
//  Created by Angelo Carasig on 3/12/2026.
//

import CoreGraphics
import Testing

@testable import Aletheia

@Suite("HeroCard")
struct HeroCardTests {
    @Test(arguments: [CGSize.zero, CGSize(width: 390, height: 0), CGSize(width: 0, height: 500)])
    func zeroSizeHasNoSample(size: CGSize) {
        #expect(HeroCard.sample(for: size) == nil)
    }

    @Test
    func sampleCoversTheOverscan() throws {
        let sample = try #require(HeroCard.sample(for: CGSize(width: 390, height: 500)))

        #expect(sample.height == 500)
        #expect(sample.width >= 390)
    }
}
