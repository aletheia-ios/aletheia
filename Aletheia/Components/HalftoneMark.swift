//
//  HalftoneMark.swift
//  Aletheia
//
//  Created by Angelo Carasig on 19/10/2026.
//

import SwiftUI

struct HalftoneMark: View {
    private enum Layout {
        static let width: CGFloat = 1.125
        static let bleed: CGFloat = 0.15
        static let fade = 0.6
        static let opacity = 0.35
        static let blur: CGFloat = 1.5
        static let dotPitch: CGFloat = 7
        static let dotSize: CGFloat = 3.5
    }

    var body: some View {
        GeometryReader { geometry in
            let side = geometry.size.width * Layout.width

            Canvas { context, size in
                let pitch = Layout.dotPitch
                for x in stride(from: pitch / 2, to: size.width, by: pitch) {
                    for y in stride(from: pitch / 2, to: size.height, by: pitch) {
                        let dot = CGRect(
                            x: x - Layout.dotSize / 2, y: y - Layout.dotSize / 2,
                            width: Layout.dotSize, height: Layout.dotSize)
                        context.fill(Path(ellipseIn: dot), with: .color(Palette.muted))
                    }
                }
            }
            .opacity(Layout.opacity)
            .mask { EmergenceMark() }
            .blur(radius: Layout.blur)
            .frame(width: side, height: side)
            .mask {
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0),
                        .init(color: .black, location: Layout.fade),
                    ],
                    startPoint: .top, endPoint: .bottom)
            }
            .offset(x: geometry.size.width * Layout.bleed)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
