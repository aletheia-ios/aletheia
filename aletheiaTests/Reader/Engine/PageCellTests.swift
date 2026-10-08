//
//  PageCellTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 24/9/2026.
//

import CoreGraphics
import Foundation
import Kingfisher
import Testing
@testable import aletheia

@MainActor
@Suite("PageCell")
struct PageCellTests {

    private static let content = CGSize(width: 200, height: 200)
    private static let viewport = CGSize(width: 100, height: 100)

    private func step(_ offset: CGPoint, forward: Bool = true, rightToLeft: Bool = false) -> CGPoint? {
        PageCell.step(
            from: offset, content: Self.content, viewport: Self.viewport,
            forward: forward, rightToLeft: rightToLeft, factor: 1)
    }

    @Test(arguments: [
            (CGPoint(x: 0, y: 0), CGPoint?(CGPoint(x: 100, y: 0))),
            (CGPoint(x: 100, y: 0), CGPoint?(CGPoint(x: 0, y: 100))),
            (CGPoint(x: 0, y: 100), CGPoint?(CGPoint(x: 100, y: 100))),
            (CGPoint(x: 100, y: 100), CGPoint?.none),
        ])
    func forwardLeftToRight(from: CGPoint, expected: CGPoint?) {
        let next = step(from)

        #expect(next == expected)
    }

    @Test(arguments: [
            (CGPoint(x: 100, y: 0), CGPoint?(CGPoint(x: 0, y: 0))),
            (CGPoint(x: 0, y: 0), CGPoint?(CGPoint(x: 100, y: 100))),
            (CGPoint(x: 0, y: 100), CGPoint?.none),
        ])
    func forwardRightToLeft(from: CGPoint, expected: CGPoint?) {
        let next = step(from, rightToLeft: true)

        #expect(next == expected)
    }

    @Test(arguments: [
            (CGPoint(x: 100, y: 100), CGPoint?(CGPoint(x: 0, y: 100))),
            (CGPoint(x: 0, y: 100), CGPoint?(CGPoint(x: 100, y: 0))),
            (CGPoint(x: 0, y: 0), CGPoint?.none),
        ])
    func backward(from: CGPoint, expected: CGPoint?) {
        let next = step(from, forward: false)

        #expect(next == expected)
    }

    @Test
    func reportsTimeOnScreen() {
        let cell = PageCell(frame: .zero)
        cell.appeared()

        let first = cell.disappeared()
        let second = cell.disappeared()

        #expect(first?.outcome == .idle)
        #expect((first?.seconds ?? -1) >= 0)
        #expect(second == nil)
    }

    @Test
    func clampsToEdge() {
        let next = PageCell.step(
            from: CGPoint(x: 80, y: 0), content: Self.content, viewport: Self.viewport,
            forward: true, rightToLeft: false, factor: 0.9)

        #expect(next == CGPoint(x: 100, y: 0))
    }

    @Test
    func supersededIgnored() throws {
        let url = try #require(URL(string: "https://example.com/7.jpg"))
        let error = KingfisherError.imageSettingError(
            reason: .notCurrentSourceTask(result: nil, error: nil, source: .network(url)))

        let response = PageCell.response(to: error, refreshed: false)

        #expect(response == .superseded)
    }

    @Test
    func missingCacheRefetches() {
        let error = KingfisherError.cacheError(reason: .imageNotExisting(key: "7"))

        let first = PageCell.response(to: error, refreshed: false)
        let second = PageCell.response(to: error, refreshed: true)

        #expect(first == .refetch)
        #expect(second == .fail)
    }

    @Test
    func otherFails() {
        let response = PageCell.response(
            to: .imageSettingError(reason: .emptySource), refreshed: false)

        #expect(response == .fail)
    }
}
