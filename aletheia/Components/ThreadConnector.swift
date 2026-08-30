//
//  ThreadConnector.swift
//  aletheia
//
//  Created by Angelo Carasig on 31/8/2026.
//

import SwiftUI

struct ThreadConnector: Shape {
    var drop: CGFloat

    var reach: CGFloat

    private static let turn: (x: CGFloat, y: CGFloat) = {
        let radians: Double = Angle(degrees: 300).radians
        let x: Double = cos(radians)
        let y: Double = sin(radians)
        return (CGFloat(x), CGFloat(-y))
    }()

    func path(in rect: CGRect) -> Path {
        var path = Path()

        let x = rect.minX
        let corner = rect.minY + rect.height * drop

        path.move(to: CGPoint(x: x, y: rect.minY))
        path.addLine(to: CGPoint(x: x, y: corner))
        path.addLine(
            to: CGPoint(
                x: x + reach * Self.turn.x,
                y: corner + reach * Self.turn.y
            )
        )

        return path
    }
}
