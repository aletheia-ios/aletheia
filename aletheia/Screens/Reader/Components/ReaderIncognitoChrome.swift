//
//  ReaderIncognitoChrome.swift
//  aletheia
//
//  Created by Angelo Carasig on 17/9/2026.
//

import SwiftUI

struct ReaderIncognitoBadge: View {
    let mode: IncognitoMode

    var body: some View {
        if mode != .off {
            ZStack {
                Circle()
                    .fill(mode == .full ? Palette.privacy : Color.black.opacity(0.85))

                Circle()
                    .stroke(Palette.privacy, lineWidth: 1.5)

                Image(systemName: "eyeglasses")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(mode == .full ? .white : Palette.privacy)
            }
            .frame(width: 18, height: 18)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

struct ReaderIncognitoNotice: View {
    let mode: IncognitoMode

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: mode == .off ? "eyeglasses" : "eye.slash")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Palette.privacy)

            Text(mode.notice)
                .font(.subheadline.weight(.semibold))
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 44)
        .glassEffect(.regular.tint(.black.opacity(0.72)), in: .capsule)
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .combine)
    }
}
