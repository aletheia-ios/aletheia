//
//  DropletShape.swift
//  Aletheia
//
//  Created by Angelo Carasig on 31/8/2026.
//

import SwiftUI

struct DropletShape: Shape {
    let strokes: [[CGPoint]]
    let brush: CGFloat
    var closed = true
    var canvas: CGRect?

    private enum Layout {
        static let dot: CGFloat = 0.001
    }

    func path(in rect: CGRect) -> Path {
        let rect = canvas ?? rect
        var line = Path()

        for stroke in strokes {
            let denormalised = stroke.map {
                CGPoint(x: rect.minX + $0.x * rect.width, y: rect.minY + $0.y * rect.height)
            }

            guard let first = denormalised.first else { continue }

            line.move(to: first)
            for point in denormalised.dropFirst() {
                line.addLine(to: point)
            }

            if denormalised.count == 1 {
                line.addLine(to: CGPoint(x: first.x + rect.width * Layout.dot, y: first.y))
            }

            if closed {
                line.closeSubpath()
            }
        }

        let brushed = line.strokedPath(
            StrokeStyle(
                lineWidth: brush * rect.width * 2,
                lineCap: .round,
                lineJoin: .round
            )
        )

        return closed ? brushed.union(line) : brushed
    }
}
