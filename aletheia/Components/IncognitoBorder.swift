//
//  IncognitoBorder.swift
//  aletheia
//
//  Created by Angelo Carasig on 18/9/2026.
//

import SwiftUI

struct IncognitoBorder: View {
    let mode: IncognitoMode

    private enum Layout {
        static let radius: CGFloat = 51
        static let inset: CGFloat = 4
        static let activityWidth: CGFloat = 2
        static let fullWidth: CGFloat = 3
        static let activityOpacity: Double = 0.55
        static let glow: CGFloat = 8
        static let glowOpacity: Double = 0.65
    }

    private var isFull: Bool { mode == .full }

    var body: some View {
        RoundedRectangle(cornerRadius: Layout.radius, style: .continuous)
            .inset(by: Layout.inset)
            .strokeBorder(
                Palette.privacy,
                lineWidth: isFull ? Layout.fullWidth : Layout.activityWidth
            )
            .shadow(
                color: Palette.privacy.opacity(isFull ? Layout.glowOpacity : 0),
                radius: Layout.glow
            )
            .opacity(mode == .off ? 0 : (isFull ? 1 : Layout.activityOpacity))
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
