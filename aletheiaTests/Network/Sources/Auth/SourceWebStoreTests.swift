//
//  SourceWebStoreTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 30/10/2026.
//

import Foundation
import Testing
@testable import aletheia

@Suite("SourceWebStore")
struct SourceWebStoreTests {

    @Test
    func identifierIsStable() {
        let first = SourceWebStore.identifier(for: "moe.aletheia.mangaball")
        let second = SourceWebStore.identifier(for: "moe.aletheia.mangaball")

        #expect(first == second)
    }

    @Test
    func identifiersDifferBetweenSlugs() {
        let ball = SourceWebStore.identifier(for: "moe.aletheia.mangaball")
        let dot = SourceWebStore.identifier(for: "moe.aletheia.mangadot")

        #expect(ball != dot)
    }

    @Test
    func identifierIsNameBased() {
        let identifier = SourceWebStore.identifier(for: "moe.aletheia.mangaball")

        #expect(identifier.uuidString.dropFirst(14).first == "5")
    }
}
