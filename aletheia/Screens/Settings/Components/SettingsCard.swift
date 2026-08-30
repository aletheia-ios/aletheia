//
//  SettingsCard.swift
//  aletheia
//
//  Created by Angelo Carasig on 21/8/2026.
//

import SwiftUI

struct SettingsCard: View {
    let title: String
    var systemImage: String? = nil
    var icon: ImageResource? = nil
    let detail: String
    var adult: Bool = false
    let action: () -> Void

    @Environment(\.dimensions) private var dimensions

    private enum Layout {
        static let glyphWidth: CGFloat = 28
        static let adultTint: Double = 0.05
        static let adultBorder: Double = 0.15
    }

    private var glass: Glass {
        guard adult else { return .regular.interactive() }
        return .regular.tint(Palette.danger.opacity(Layout.adultTint)).interactive()
    }

    var body: some View {
        HStack(spacing: dimensions.spacing.space12) {
            Glyph
                .frame(width: Layout.glyphWidth)

            VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                Text(title)
                    .font(.subheadline)
                    .fontWeight(.semibold)

                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .contentTransition(.opacity)
                    .animation(.settle, value: detail)
            }

            Spacer(minLength: 0)

            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(dimensions.spacing.space12)
        .frame(minHeight: dimensions.touchTarget)
        .glassEffect(
            glass,
            in: .rect(cornerRadius: dimensions.radius.radius12, style: .continuous)
        )
        .overlay {
            if adult {
                RoundedRectangle(cornerRadius: dimensions.radius.radius12, style: .continuous)
                    .strokeBorder(.danger.opacity(Layout.adultBorder), lineWidth: 1)
            }
        }
        .contentShape(.rect)
        .tappable(action: action)
    }

    @ViewBuilder
    private var Glyph: some View {
        if let icon {
            Image(icon)
                .resizable()
                .scaledToFit()
                .clipShape(.rect(cornerRadius: dimensions.radius.radius4))
        } else if let systemImage {
            Image(systemName: systemImage)
                .font(.title3)
                .foregroundStyle(.secondary)
        }
    }
}
