//
//  EmergenceMark.swift
//  aletheia
//
//  Created by Angelo Carasig on 18/10/2026.
//

import SwiftUI

struct EmergenceMark: View {
    var lineWidth: CGFloat = 1

    private enum Layout {
        static let lineOpacity = 0.6
        static let backOpacity = 0.55
        static let reflectionOpacity = 0.18
    }

    var body: some View {
        ZStack {
            Part.surface
                .stroke(lineWidth: lineWidth)
                .opacity(Layout.lineOpacity)
            Part.front
            Part.back
                .opacity(Layout.backOpacity)
            Part.reflection
                .opacity(Layout.reflectionOpacity)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }

    private enum Part: Shape {
        case surface, front, back, reflection

        private static let origin = CGPoint(x: 20, y: 24)
        private static let side: CGFloat = 70

        func path(in rect: CGRect) -> Path {
            let scale = min(rect.width, rect.height) / Self.side
            func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(
                    x: rect.minX + (x - Self.origin.x) * scale,
                    y: rect.minY + (y - Self.origin.y) * scale)
            }

            var path = Path()
            switch self {
            case .surface:
                path.move(to: p(20, 74))
                path.addLine(to: p(90, 74))
            case .front:
                path.move(to: p(43, 74))
                path.addCurve(to: p(53, 44), control1: p(48, 70), control2: p(51, 56))
                path.addCurve(to: p(55, 32), control1: p(54, 36), control2: p(55, 32))
                path.addLine(to: p(55, 74))
                path.closeSubpath()
            case .back:
                path.move(to: p(67, 74))
                path.addCurve(to: p(57, 44), control1: p(62, 70), control2: p(59, 56))
                path.addCurve(to: p(55, 32), control1: p(56, 36), control2: p(55, 32))
                path.addLine(to: p(55, 74))
                path.closeSubpath()
            case .reflection:
                path.move(to: p(40, 74))
                path.addCurve(to: p(55, 87), control1: p(46, 82), control2: p(50, 86))
                path.addCurve(to: p(70, 74), control1: p(60, 86), control2: p(64, 82))
                path.closeSubpath()
            }
            return path
        }
    }
}
