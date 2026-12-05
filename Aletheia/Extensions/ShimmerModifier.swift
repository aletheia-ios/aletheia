//
//  ShimmerModifier.swift
//  Aletheia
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
    @State private var onScreen = false

    @ViewBuilder
    func body(content: Content) -> some View {
        if reduceMotion {
            content.opacity(ShimmerStyle.dim)
        } else {
            content
                .mask {
                    TimelineView(.animation(minimumInterval: ShimmerStyle.frame, paused: !onScreen))
                    {
                        context in
                        Rectangle()
                            .modifier(
                                Sweep(
                                    progress: ShimmerStyle.progress(
                                        at: context.date.timeIntervalSinceReferenceDate)))
                    }
                }
                .onScreenChange { onScreen = $0 }
        }
    }

}

private struct Sweep: ViewModifier {
    let progress: CGFloat

    func body(content: Content) -> some View {
        let start = ShimmerStyle.point(progress: progress)
        content.foregroundStyle(
            LinearGradient(
                colors: [
                    .black.opacity(ShimmerStyle.floor), .black, .black.opacity(ShimmerStyle.floor),
                ],
                startPoint: .init(x: start, y: start),
                endPoint: .init(x: start + ShimmerStyle.band, y: start + ShimmerStyle.band)
            ))
    }
}
