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

    @Test
    func packPerContract() {
        let options = RecommendationModelOption.all

        let v4 = options.filter { $0.pack() is V4Pack }.map(\.packId)
        let v3 = options.filter { $0.pack() is V3Pack }.map(\.packId)

        #expect(v4 == ["v4"])
        #expect(v3 == ["v3", "v3.5"])
        #expect(options.first { $0.packId == "v4" }?.contract == V4Pack.contract)
        #expect(options.filter { $0.packId != "v4" }.allSatisfy { $0.contract == V3Pack.contract })
    }
}
