//
//  StrokeGeometry.swift
//  aletheia
//
//  Created by Angelo Carasig on 31/8/2026.
//

import SwiftUI

enum StrokeGeometry {
    static func distance(from lhs: [CGPoint], to rhs: [CGPoint], in size: CGSize) -> CGFloat {
        var best = CGFloat.greatestFiniteMagnitude

        for first in segments(of: lhs, in: size) {
            for second in segments(of: rhs, in: size) {
                best = min(best, distance(first, second))
                if best == 0 { return 0 }
            }
        }

        return best
    }

    private static func segments(of points: [CGPoint], in size: CGSize) -> [(CGPoint, CGPoint)] {
        let scaled = points.map { CGPoint(x: $0.x * size.width, y: $0.y * size.height) }

        guard scaled.count > 1 else { return scaled.map { ($0, $0) } }

        return zip(scaled, scaled.dropFirst()).map { ($0, $1) }
    }

    private static func distance(_ lhs: (CGPoint, CGPoint), _ rhs: (CGPoint, CGPoint)) -> CGFloat {
        if crosses(lhs, rhs) { return 0 }

        return min(
            distance(lhs.0, rhs), distance(lhs.1, rhs),
            distance(rhs.0, lhs), distance(rhs.1, lhs)
        )
    }

    private static func distance(_ point: CGPoint, _ segment: (CGPoint, CGPoint)) -> CGFloat {
        let dx = segment.1.x - segment.0.x
        let dy = segment.1.y - segment.0.y
        let lengthSquared = dx * dx + dy * dy

        guard lengthSquared > 0 else {
            return hypot(point.x - segment.0.x, point.y - segment.0.y)
        }

        let projection =
            ((point.x - segment.0.x) * dx + (point.y - segment.0.y) * dy) / lengthSquared
        let clamped = min(1, max(0, projection))

        return hypot(
            point.x - (segment.0.x + clamped * dx),
            point.y - (segment.0.y + clamped * dy)
        )
    }

    private static func crosses(_ lhs: (CGPoint, CGPoint), _ rhs: (CGPoint, CGPoint)) -> Bool {
        let a = orientation(rhs.0, rhs.1, lhs.0)
        let b = orientation(rhs.0, rhs.1, lhs.1)
        let c = orientation(lhs.0, lhs.1, rhs.0)
        let d = orientation(lhs.0, lhs.1, rhs.1)

        return (a > 0) != (b > 0) && (c > 0) != (d > 0)
    }

    private static func orientation(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint) -> CGFloat {
        (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
    }
}
