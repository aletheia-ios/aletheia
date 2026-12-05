//
//  OnScreenModifier.swift
//  Aletheia
//
//  Created by Angelo Carasig on 2/12/2026.
//

import SwiftUI

enum OnScreen {
    static let threshold: Double = 0.01

    static func isOnScreen(appeared: Bool, scrolledOn: Bool, scene: ScenePhase) -> Bool {
        appeared && scrolledOn && scene == .active
    }
}

extension View {
    func onScreenChange(_ action: @escaping (Bool) -> Void) -> some View {
        modifier(OnScreenTracker(action: action))
    }
}

private struct OnScreenTracker: ViewModifier {
    let action: (Bool) -> Void

    @Environment(\.scenePhase) private var scenePhase
    @State private var appeared = false
    @State private var scrolledOn = true

    func body(content: Content) -> some View {
        content
            .onAppear { appeared = true }
            .onDisappear { appeared = false }
            .onScrollVisibilityChange(threshold: OnScreen.threshold) { scrolledOn = $0 }
            .onChange(
                of: OnScreen.isOnScreen(
                    appeared: appeared, scrolledOn: scrolledOn, scene: scenePhase),
                initial: true
            ) { _, onScreen in
                action(onScreen)
            }
    }
}
