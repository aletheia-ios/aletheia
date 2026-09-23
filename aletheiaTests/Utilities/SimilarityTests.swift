//
//  SimilarityTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Testing
@testable import aletheia

@Suite("Similarity")
struct SimilarityTests {

    @Test(arguments: [
            ("Solo Leveling", "Solo Leveling"),
            ("Solo Leveling", "solo leveling"),
            ("Solo Leveling!", "solo-leveling"),
            ("Sh\u{14D}nen", "shonen"),
            ("  Tower   of God ", "tower of god"),
        ])
    func identical(left: String, right: String) {
        let score = Similarity.score(left, right)

        #expect(score == 1)
    }

    @Test
    func subsetCapped() {
        let score = Similarity.score("Solo Leveling", "Solo Leveling Ragnarok")

        #expect(score == 0.95)
    }

    @Test(arguments: [("", "Solo Leveling"), ("Solo Leveling", ""), ("", ""), ("!!!", "abc")])
    func emptySide(left: String, right: String) {
        let score = Similarity.score(left, right)

        #expect(score == 0)
    }

    @Test
    func disjoint() {
        let score = Similarity.score("abc", "xyz")

        #expect(score == 0)
    }

    @Test(arguments: [
            ("Solo Leveling", "Solo Leveling Ragnarok"),
            ("Tower of God", "God of Tower"),
            ("Omniscient Reader", "Omniscient Readers Viewpoint"),
            ("One Piece", "Two Pieces"),
        ])
    func symmetric(left: String, right: String) {
        let forward = Similarity.score(left, right)
        let backward = Similarity.score(right, left)

        #expect(forward == backward)
    }

    @Test
    func nearIdentical() {
        let score = Similarity.score("Solo Leveling", "Solo Levelling")

        #expect(score > 0.9)
        #expect(score < 1)
    }

    @Test
    func normalisedOverload() {
        let left = Similarity.normalized("Tower of God!")
        let right = Similarity.normalized("tower  of  god")

        #expect(left == "tower of god")
        #expect(right == left)

        let score = Similarity.score(normalized: left, normalized: right)

        #expect(score == 1)
    }
}
