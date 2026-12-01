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

struct Shimmer: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var appeared = false
    @State private var scrolledAway = false

    private enum Timing {
        static let rest: TimeInterval = 0.25
        static let sweep: TimeInterval = 1.5
        static let frame: TimeInterval = 1.0 / 30
    }

    @ViewBuilder
    func body(content: Content) -> some View {
        if reduceMotion {
            content.opacity(0.55)
        } else {
            content
                .mask {
                    TimelineView(
                        .animation(
                            minimumInterval: Timing.frame,
                            paused: Self.paused(
                                appeared: appeared, scrolledAway: scrolledAway, scene: scenePhase))
                    ) { context in
                        Rectangle()
                            .modifier(Sweep(progress: progress(at: context.date)))
                    }
                }
                .onAppear { appeared = true }
                .onDisappear { appeared = false }
                .onScrollVisibilityChange(threshold: 0.01) { visible in scrolledAway = !visible }
        }
    }

    static func paused(appeared: Bool, scrolledAway: Bool, scene: ScenePhase) -> Bool {
        !appeared || scrolledAway || scene != .active
    }

    private func progress(at date: Date) -> CGFloat {
        let elapsed = date.timeIntervalSinceReferenceDate
            .truncatingRemainder(dividingBy: Timing.rest + Timing.sweep)
        return max(elapsed - Timing.rest, 0) / Timing.sweep
    }
}

private struct Sweep: ViewModifier {
    let progress: CGFloat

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
