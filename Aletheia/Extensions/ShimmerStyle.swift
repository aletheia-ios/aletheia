//
//  ShimmerStyle.swift
//  Aletheia
//
//  Created by Angelo Carasig on 3/12/2026.
//

import CoreGraphics
import Foundation

enum ShimmerStyle {
    static let rest: TimeInterval = 0.25
    static let sweep: TimeInterval = 1.5
    static let period: TimeInterval = rest + sweep
    static let frame: TimeInterval = 1.0 / 30
    static let start: CGFloat = -0.3
    static let band: CGFloat = 0.3
    static let floor: Double = 0.4
    static let dim: Double = 0.55
    static let fill: Double = 0.1

    static func progress(at elapsed: TimeInterval) -> CGFloat {
        CGFloat(max(elapsed.truncatingRemainder(dividingBy: period) - rest, 0) / sweep)
    }

    static func point(progress: CGFloat) -> CGFloat {
        start + progress * (1 - start)
    }
}
