//
//  ChapterProximityTests.swift
//  Tests
//
//  Created by Angelo Carasig on 1/12/2026.
//

import CoreGraphics
import Testing

@testable import Aletheia

@MainActor
@Suite("ChapterProximity")
struct ChapterProximityTests {

    @Test
    func asksOnceNearEnd() {
        var proximity = ChapterProximity()

        let first = proximity.check(offset: 1600, extent: 800, content: 2800, threshold: 500)
        let second = proximity.check(offset: 1700, extent: 800, content: 2800, threshold: 500)

        #expect(first == [.end])
        #expect(second.isEmpty)
    }

    @Test
    func rearmsAfterLeaving() {
        var proximity = ChapterProximity()
        _ = proximity.check(offset: 1600, extent: 800, content: 2800, threshold: 500)
        _ = proximity.check(offset: 1000, extent: 800, content: 2800, threshold: 500)

        let again = proximity.check(offset: 1600, extent: 800, content: 2800, threshold: 500)

        #expect(again == [.end])
    }

    @Test
    func resetRearms() {
        var proximity = ChapterProximity()
        _ = proximity.check(offset: 1600, extent: 800, content: 2800, threshold: 500)

        proximity.reset()
        let again = proximity.check(offset: 1600, extent: 800, content: 2800, threshold: 500)

        #expect(again == [.end])
    }

    @Test
    func asksBothEndsWhenShort() {
        var proximity = ChapterProximity()

        let needed = proximity.check(offset: 0, extent: 800, content: 900, threshold: 500)

        #expect(needed == [.end, .start])
    }
}
