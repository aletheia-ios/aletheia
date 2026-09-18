//
//  SearchVisibilityTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Testing
@testable import aletheia

@Suite("SearchVisibility.hides")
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
        let source = adult

        let hidden = visibility.hides(adultSource: source)

        #expect(hidden == expected)
    }
}
