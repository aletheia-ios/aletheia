//
//  TranslationBorder.swift
//  aletheia
//
//  Created by Angelo Carasig on 1/9/2026.
//

import SwiftUI

struct TranslationBorder: View {
    let mode: TranslationMode

    private enum Layout {
        static let radius: CGFloat = 55
        static let width: CGFloat = 4
        static let glow: CGFloat = 10
        static let glowOpacity: Double = 0.7
        static let restingOpacity: Double = 0.25
    }

    private var painting: Bool {
        mode == .painting
    }

    var body: some View {
        RoundedRectangle(cornerRadius: Layout.radius, style: .continuous)
            .strokeBorder(Palette.brand, lineWidth: Layout.width)
            .shadow(
                color: Palette.brand.opacity(painting ? Layout.glowOpacity : 0),
                radius: Layout.glow
            )
            .opacity(painting ? 1 : Layout.restingOpacity)
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .animation(.settle, value: mode)
    }
}

#Preview("Painting") {
    ZStack {
        Color.black
        TranslationBorder(mode: .painting)
    }
    .ignoresSafeArea()
}

#Preview("Scrolling") {
    ZStack {
        Color.black
        TranslationBorder(mode: .scrolling)
    }
    .ignoresSafeArea()
}
