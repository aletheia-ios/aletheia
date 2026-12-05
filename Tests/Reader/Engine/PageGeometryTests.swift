//
//  PageGeometryTests.swift
//  Tests
//
//  Created by Angelo Carasig on 1/12/2026.
//

import CoreGraphics
import Foundation
import Testing

@testable import Aletheia

@MainActor
@Suite("PageGeometry")
struct PageGeometryTests {
    private let frame = PageGeometry.Frame(
        mode: .infinite, width: 100, viewport: CGSize(width: 100, height: 800))

    private func page(_ chapter: ReaderChapter.ID, _ index: Int) -> ReaderPage {
        ReaderPage(
            chapter: chapter, index: index, url: Seed.url.appending(path: "\(chapter)/\(index)"))
    }

    @Test
    func learnsMedianAfterFourSamples() {
        var geometry = PageGeometry()
        let unseen = page(1, 99)
        for (index, ratio) in [1.0, 3.0, 2.0].enumerated() {
            geometry.record(CGSize(width: 100, height: 100 * ratio), for: page(1, index))
        }
        let fallback = geometry.extent(of: .page(unseen), in: frame)

        geometry.record(CGSize(width: 100, height: 400), for: page(1, 3))

        #expect(fallback == 100 * Orientation.infinite.fallbackPageRatio)
        #expect(geometry.extent(of: .page(unseen), in: frame) == 300)
    }

    @Test
    func capsSamplesAtTwelve() {
        var geometry = PageGeometry()
        for index in 0..<12 {
            geometry.record(CGSize(width: 100, height: 100), for: page(1, index))
        }
        for index in 12..<25 {
            geometry.record(CGSize(width: 100, height: 500), for: page(1, index))
        }

        #expect(geometry.extent(of: .page(page(1, 99)), in: frame) == 100)
    }

    @Test
    func anchorRoundTrips() {
        var geometry = PageGeometry()
        let flat: [ReaderItem] = [
            .separator(.start), .page(page(1, 0)), .page(page(1, 1)), .separator(.after(1)),
        ]
        geometry.record(CGSize(width: 100, height: 200), for: page(1, 0))
        geometry.record(CGSize(width: 100, height: 150), for: page(1, 1))
        geometry.refreshSeparatorExtents(in: flat) { _ in 40 }

        let anchor = geometry.anchor(at: 315, in: flat, frame: frame)

        #expect(anchor == PageGeometry.Anchor(index: 2, fraction: 0.5))
        #expect(anchor.map { geometry.position(of: $0, in: flat, frame: frame) } == 315)
        #expect(geometry.total(of: flat, in: frame) == 430)
    }

    @Test
    func pagedUsesViewport() {
        let paged = PageGeometry.Frame(
            mode: .leftToRight, width: 100, viewport: CGSize(width: 390, height: 844))

        #expect(PageGeometry().extent(of: .page(page(1, 0)), in: paged) == 390)
    }
}
