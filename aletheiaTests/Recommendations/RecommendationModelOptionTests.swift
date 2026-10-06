//
//  RecommendationModelOptionTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 6/10/2026.
//

import Foundation
import Testing
@testable import aletheia

@Suite("RecommendationModelOption")
struct RecommendationModelOptionTests {

    @Test
    func separateVersions() {
        let options = RecommendationModelOption.all

        let ids = Set(options.map(\.packId))
        let manifests = Set(options.map(\.manifest))
        let packages = Set(options.map(\.package))

        #expect(ids.count == options.count)
        #expect(manifests.count == options.count)
        #expect(packages.count == options.count)
    }
}
