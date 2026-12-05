//
//  DropletTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import CoreGraphics
import Testing

@testable import Aletheia

@Suite("Droplet")
struct DropletTests {

    private static let size = CGSize(width: 100, height: 100)

    private static let lasso = Droplet(
        strokes: [
            [
                CGPoint(x: 0.1, y: 0.1), CGPoint(x: 0.9, y: 0.1), CGPoint(x: 0.9, y: 0.9),
                CGPoint(x: 0.1, y: 0.9),
            ]
        ],
        brush: 0.01, origin: .drawn)

    @Test
    func insideLasso() {
        let stroke = [CGPoint(x: 0.5, y: 0.5), CGPoint(x: 0.55, y: 0.5)]

        let overlaps = Self.lasso.overlaps(stroke, within: 1, in: Self.size)

        #expect(overlaps)
    }

    @Test
    func reachDecides() {
        let stroke = [CGPoint(x: 0.99, y: 0.99), CGPoint(x: 0.98, y: 0.99)]

        let short = Self.lasso.overlaps(stroke, within: 1, in: Self.size)
        let long = Self.lasso.overlaps(stroke, within: 20, in: Self.size)

        #expect(!short)
        #expect(long)
    }

    @Test
    func phaseNames() {
        let names = [
            Droplet.Phase.reading, .read, .translating("a"), .done("b"), .blank, .unavailable(nil),
            .failed(.offline),
        ].map(\.name)

        #expect(
            names == [
                "reading", "read", "translating", "done", "blank", "unavailable", "failed(offline)",
            ])
    }

    @Test(arguments: [
        (["THE BALL BOUNCED", "AWAY BEFORE IT"], "THE BALL BOUNCED AWAY BEFORE IT"),
        (
            ["\u{3053}\u{308C}\u{306F}\u{4F55}", "\u{3067}\u{3059}\u{304B}"],
            "\u{3053}\u{308C}\u{306F}\u{4F55}\u{3067}\u{3059}\u{304B}"
        ),
    ])
    func joinsLines(lines: [String], expected: String) {
        var droplet = Self.lasso
        droplet.lines = lines

        #expect(droplet.text == expected)
    }

    @Test
    func textFollowsLines() {
        var droplet = Self.lasso
        droplet.lines = ["FIRST LINE"]

        droplet.lines.append("SECOND LINE")
        let appended = droplet.text
        droplet.lines = []

        #expect(appended == "FIRST LINE SECOND LINE")
        #expect(droplet.text == nil)
    }

    @Test
    func unreadHasNoText() {
        #expect(Self.lasso.text == nil)
    }
}
