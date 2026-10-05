//
//  ShimmerModifier.swift
//  aletheia
//
//  Created by Angelo Carasig on 5/8/2026.
//

import SwiftUI

extension View {
    @ViewBuilder
    func shimmer() -> some View {
        modifier(Shimmer())
    }
}

private struct Shimmer: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isInitial = true

    @ViewBuilder
    func body(content: Content) -> some View {
        if reduceMotion {
            content.opacity(0.55)
        } else {
            content
                .mask {
                    Rectangle()
                        .animation(
                            .linear(duration: 1.5).delay(0.25).repeatForever(autoreverses: false)
                        ) {
                            $0.modifier(Sweep(progress: isInitial ? 0 : 1))
                        }
                }
                .onAppear { isInitial = false }
        }
    }
}

private struct Sweep: ViewModifier, Animatable {
    var progress: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let start = -0.3 + progress * 1.3
        content.foregroundStyle(
            LinearGradient(
                colors: [.black.opacity(0.4), .black, .black.opacity(0.4)],
                startPoint: .init(x: start, y: start),
                endPoint: .init(x: start + 0.3, y: start + 0.3)
            ))
    }
}
