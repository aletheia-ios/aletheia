//
//  RecommendationTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 6/10/2026.
//

import Testing
@testable import aletheia

@Suite("CatalogType.guess")
struct CatalogTypeGuessTests {

    @Test
    func explicitTag() {
        let manhwa = CatalogType.guess(tags: ["Action", "Manhwa"], titles: ["X"])
        let manhua = CatalogType.guess(tags: ["Long Strip", "manhua"], titles: ["나"])

        #expect(manhwa == .manhwa)
        #expect(manhua == .manhua)
    }

    @Test(arguments: ["Long Strip", "Longstrip", "Webtoon"])
    func longStrip(tag: String) {
        let type = CatalogType.guess(tags: [tag], titles: ["Solo Leveling", "나 혼자만 레벨업"])

        #expect(type == .manhwa)
    }

    @Test
    func chineseStrip() {
        let type = CatalogType.guess(tags: ["Longstrip"], titles: ["Tales of Demons", "妖神记"])

        #expect(type == .manhua)
    }

    @Test
    func kanaStrip() {
        let type = CatalogType.guess(tags: ["Longstrip"], titles: ["妖神记", "ようしんき"])

        #expect(type == .manhwa)
    }

    @Test
    func koreanAltTitles() {
        let type = CatalogType.guess(
            tags: ["Romance"], titles: ["The Apothecary Diaries", "약사의 혼잣말", "薬屋のひとりごと"])

        #expect(type == .manga)
    }
}
