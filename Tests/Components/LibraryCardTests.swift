//
//  LibraryCardTests.swift
//  Tests
//
//  Created by Angelo Carasig on 15/10/2026.
//

import Testing

@testable import Aletheia

@Suite("LibraryCard")
struct LibraryCardTests {
    @Test(arguments: [LibraryCard.Activity.queued, .checking])
    func refreshWhileSelecting(activity: LibraryCard.Activity) {
        let picked = LibraryCard.coverState(activity: activity, selected: true)
        let unpicked = LibraryCard.coverState(activity: activity, selected: false)

        #expect(picked == LibraryCard.CoverState(activity: activity, check: .corner))
        #expect(unpicked == LibraryCard.CoverState(activity: activity, check: nil))
    }

    @Test
    func obscuredTitle() {
        #expect(LibraryCard.displayedTitle("Berserk", obscured: false) == "Berserk")
        #expect(
            LibraryCard.displayedTitle("Berserk", obscured: true) == BrailleText.encode("Berserk"))
        #expect(LibraryCard.displayedTitle("Berserk", obscured: true) != "Berserk")
    }

    @Test
    func refreshFinished() {
        #expect(
            LibraryCard.coverState(activity: nil, selected: true)
                == LibraryCard.CoverState(check: .centre))
        #expect(LibraryCard.coverState(activity: nil, selected: false) == LibraryCard.CoverState())
        #expect(LibraryCard.coverState(activity: nil, selected: nil) == LibraryCard.CoverState())
    }
}
