//
//  Droplet.swift
//  aletheia
//
//  Created by Angelo Carasig on 31/8/2026.
//

import SwiftUI

struct Droplet: Identifiable, Equatable {
    let id = UUID()
    let strokes: [[CGPoint]]
    var phase: Phase = .reading

    enum Phase: Equatable {
        case reading
        case translating(String)
        case done(String)
        case blank
        case unavailable
        case failed(TranslationError)
    }

    func overlaps(_ stroke: [CGPoint], within reach: CGFloat, brush: CGFloat, in size: CGSize)
        -> Bool
    {
        let near = strokes.contains {
            StrokeGeometry.distance(from: $0, to: stroke, in: size) <= reach
        }

        guard !near else { return true }

        let region = DropletShape(strokes: strokes, brush: brush)
            .path(in: CGRect(origin: .zero, size: size))

        return stroke.contains {
            region.contains(CGPoint(x: $0.x * size.width, y: $0.y * size.height))
        }
    }
}
