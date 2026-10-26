//
//  ReaderTapZonesTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 26/10/2026.
//

import CoreGraphics
import Testing
@testable import aletheia

@Suite("ReaderTapZones")
struct ReaderTapZonesTests {

    private static let size = CGSize(width: 100, height: 100)
    private static let points = [
        CGPoint(x: 5, y: 50),
        CGPoint(x: 50, y: 50),
        CGPoint(x: 95, y: 50),
        CGPoint(x: 50, y: 5),
        CGPoint(x: 50, y: 95),
    ]

    @Test(arguments: ReaderTapZones.Layout.allCases, [false, true])
    func zoomedTapsOpenMenu(layout: ReaderTapZones.Layout, reversed: Bool) {
        let actions = Self.points.map {
            ReaderTapZones.action(
                at: $0, in: Self.size, layout: layout, reversed: reversed, zoomed: true)
        }

        #expect(actions.allSatisfy { $0 == .menu })
    }

    @Test(arguments: [
            (CGPoint(x: 5, y: 50), ReaderTapZones.Action.previous),
            (CGPoint(x: 50, y: 50), .menu),
            (CGPoint(x: 95, y: 50), .next),
        ])
    func unzoomedTapsUseZones(point: CGPoint, expected: ReaderTapZones.Action) {
        let action = ReaderTapZones.action(
            at: point, in: Self.size, layout: .edge, reversed: false, zoomed: false)

        #expect(action == expected)
    }
}
