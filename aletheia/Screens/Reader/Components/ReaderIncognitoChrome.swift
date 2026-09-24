//
//  ReaderIncognitoChrome.swift
//  aletheia
//
//  Created by Angelo Carasig on 17/9/2026.
//

import SwiftUI

struct ReaderIncognitoBadge: View {
    let mode: IncognitoMode

    static let overhang: CGFloat = 4

    private enum Layout {
        static let size: CGFloat = 18
        static let glyph: CGFloat = 8
        static let stroke: CGFloat = 1.5
        static let fillOpacity: Double = 0.85
    }

    var body: some View {
        if mode != .off {
            ZStack {
                Circle()
                    .fill(mode == .full ? Palette.privacy : Color.black.opacity(Layout.fillOpacity))

                Circle()
                    .stroke(Palette.privacy, lineWidth: Layout.stroke)

                Image(systemName: "eyeglasses")
                    .font(.system(size: Layout.glyph, weight: .bold))
                    .foregroundStyle(mode == .full ? .white : Palette.privacy)
            }
            .frame(width: Layout.size, height: Layout.size)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

struct ReaderIncognitoNotice: View {
    let mode: IncognitoMode

    @Environment(\.dimensions) private var dimensions

    private enum Layout {
        static let tintOpacity: Double = 0.72
    }

    var body: some View {
        HStack(spacing: dimensions.spacing.space8) {
            Image(systemName: mode == .off ? "eyeglasses" : "eye.slash")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Palette.privacy)

            Text(mode.notice)
                .font(.subheadline.weight(.semibold))
        }
        .padding(.horizontal, dimensions.spacing.space16)
        .frame(minHeight: dimensions.touchTarget)
        .glassEffect(.regular.tint(.black.opacity(Layout.tintOpacity)), in: .capsule)
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .combine)
    }
}
