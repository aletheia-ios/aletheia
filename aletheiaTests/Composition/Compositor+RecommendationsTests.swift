//
//  Compositor+RecommendationsTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 6/10/2026.
//

import Foundation
import Testing
@testable import aletheia

@MainActor
@Suite("Compositor.Recommendations")
struct CompositorRecommendationsTests {
    private let option = RecommendationModelOption.all[0]

    @Test
    func flagsOtherContract() async {
        let models = Compositor.Recommendations(
            network: ManifestServer(
                #"{"version": "x", "base": "https://models.test/", "files": [], "contract": "aletheia.recommender/4"}"#
            ))

        await models.refresh()

        let state = models.state(option)
        #expect(state.failure?.sentence == "Update \(Constants.App.name) to use this model.")
        #expect(state.available == nil)
    }

    @Test
    func quietWhenOffline() async {
        let models = Compositor.Recommendations(network: ManifestServer(nil))

        await models.refresh()

        #expect(models.state(option).failure == nil)
    }
}
