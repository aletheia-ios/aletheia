//
//  StrokeGeometryTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import CoreGraphics
import Testing

@testable import Aletheia

@Suite("StrokeGeometry")
struct StrokeGeometryTests {

    @Test
    func parallel() {
        let top = [CGPoint(x: 0, y: 0), CGPoint(x: 1, y: 0)]
        let lower = [CGPoint(x: 0, y: 0.5), CGPoint(x: 1, y: 0.5)]

        let distance = StrokeGeometry.distance(
            from: top, to: lower, in: CGSize(width: 100, height: 200))

        #expect(distance == 100)
    }

    @Test
    func crossing() {
        let across = [CGPoint(x: 0, y: 0.5), CGPoint(x: 1, y: 0.5)]
        let down = [CGPoint(x: 0.5, y: 0), CGPoint(x: 0.5, y: 1)]

        let distance = StrokeGeometry.distance(
            from: across, to: down, in: CGSize(width: 10, height: 10))

        #expect(distance == 0)
    }

    @Test
    func taps() {
        let first = [CGPoint(x: 0, y: 0)]
        let second = [CGPoint(x: 0.3, y: 0.4)]

        let distance = StrokeGeometry.distance(
            from: first, to: second, in: CGSize(width: 10, height: 10))

        #expect(abs(distance - 5) < 0.0001)
    }

    @Test
    func clampsToEndpoint() {
        let segment = [CGPoint(x: 0, y: 0), CGPoint(x: 0.5, y: 0)]
        let point = [CGPoint(x: 0.8, y: 0.4)]

        let distance = StrokeGeometry.distance(
            from: segment, to: point, in: CGSize(width: 10, height: 10))

        #expect(abs(distance - 5) < 0.0001)
    }
}
