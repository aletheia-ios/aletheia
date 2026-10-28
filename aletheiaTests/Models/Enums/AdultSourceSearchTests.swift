//
//  AdultSourceSearchTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 29/10/2026.
//

import Testing
@testable import aletheia

@Suite("AdultSourceSearch")
struct AdultSourceSearchTests {

    @Test(arguments: [
            (AdultSourceSearch.hidden, false, false),
            (.blurred, true, true),
            (.shown, true, false),
        ])
    func states(state: AdultSourceSearch, joins: Bool, blurs: Bool) {
        #expect(state.joinsSearch == joins)
        #expect(state.blursCovers == blurs)
    }

    @Test(arguments: AdultSourceSearch.allCases)
    func explicitChoiceWins(state: AdultSourceSearch) {
        let hidden = SearchVisibility.hidden.hides(
            adultSource: true, includingAdultSources: state.joinsSearch)
        let shown = SearchVisibility.shown.hides(
            adultSource: true, includingAdultSources: state.joinsSearch)
        let unset = SearchVisibility.unset.hides(
            adultSource: true, includingAdultSources: state.joinsSearch)

        #expect(hidden)
        #expect(!shown)
        #expect(unset == !state.joinsSearch)
    }
}
