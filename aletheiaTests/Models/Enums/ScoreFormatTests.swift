//
//  ScoreFormatTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Testing
@testable import aletheia

@Suite("ScoreFormat")
struct ScoreFormatTests {

    @Test(arguments: [
            (ScoreFormat.point100, 73, "73"),
            (.point10Decimal, 85, "8.5"),
            (.point10, 85, "9"),
            (.point10, 84, "8"),
            (.point5, 50, "3"),
            (.point5, 100, "5"),
            (.point3, 85, "Loved"),
            (.point3, 60, "Liked"),
            (.point3, 35, "Disliked"),
        ])
    func label(format: ScoreFormat, raw: Int, expected: String) {
        let label = format.label(for: raw)

        #expect(label == expected)
    }

    @Test(arguments: ScoreFormat.allCases)
    func unscored(format: ScoreFormat) {
        let label = format.label(for: 0)

        #expect(label == "No Score")
    }

    @Test(arguments: [
            (ScoreFormat.point100, 101), (.point10Decimal, 21), (.point10, 11), (.point5, 6),
            (.point3, 4),
        ])
    func steps(format: ScoreFormat, count: Int) {
        let steps = format.steps

        #expect(steps.count == count)
        #expect(steps.first == 0)
        #expect(steps.allSatisfy { (0...100).contains($0) })
    }

    @Test(arguments: [(0, 0), (84, 8), (85, 9), (100, 10), (150, 10), (-20, 0)])
    func toMal(raw: Int, expected: Int) {
        let score = ScoreFormat.mal(from: raw)

        #expect(score == expected)
    }

    @Test(arguments: [(0, 0), (7, 70), (10, 100), (11, 100), (-1, 0)])
    func fromMal(score: Int, expected: Int) {
        let raw = ScoreFormat.raw(fromMal: score)

        #expect(raw == expected)
    }
}
