//
//  SearchVisibilityTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Testing
@testable import aletheia

@Suite("SearchVisibility")
struct SearchVisibilityTests {

    @Test(arguments: [
            (SearchVisibility.unset, false, false),
            (.unset, true, true),
            (.hidden, false, true),
            (.hidden, true, true),
            (.shown, false, false),
            (.shown, true, false),
        ])
    func hides(visibility: SearchVisibility, adult: Bool, expected: Bool) {
        let hidden = visibility.hides(adultSource: adult)

        #expect(hidden == expected)
    }

    @Test(arguments: [
            (SearchVisibility.unset, false, false, false),
            (.unset, false, true, false),
            (.unset, true, false, true),
            (.unset, true, true, false),
            (.hidden, true, true, true),
            (.hidden, false, true, true),
            (.shown, true, false, false),
            (.shown, false, false, false),
        ])
    func hidesWithSwitch(
        visibility: SearchVisibility, adult: Bool, switchOn: Bool, expected: Bool
    ) {
        let hidden = visibility.hides(adultSource: adult, includingAdultSources: switchOn)

        #expect(hidden == expected)
    }
}
