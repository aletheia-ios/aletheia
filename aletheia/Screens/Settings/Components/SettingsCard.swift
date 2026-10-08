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
    var icon: URL? = nil
    let detail: String
    var adult: Bool = false
    var enabled: Bool = true
    let action: () -> Void

    @Environment(\.dimensions) private var dimensions

    private enum Layout {
        static let glyphWidth: CGFloat = 28
        static let adultTint: Double = 0.12
    }

    var body: some View {
        HStack(spacing: dimensions.spacing.space12) {
            Glyph
                .frame(width: Layout.glyphWidth)

            VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                Text(title)
                    .font(.subheadline)
                    .fontWeight(.semibold)

                if !detail.isEmpty {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .contentTransition(.opacity)
                        .animation(.settle, value: detail)
                }
            }

            Spacer(minLength: 0)

            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(dimensions.spacing.space12)
        .frame(minHeight: dimensions.touchTarget)
        .background(
            adult ? Palette.danger.opacity(Layout.adultTint) : .clear,
            in: .rect(cornerRadius: dimensions.radius.radius12, style: .continuous)
        )
        .background(
            Palette.surface,
            in: .rect(cornerRadius: dimensions.radius.radius12, style: .continuous)
        )
        .contentShape(.rect)
        .opacity(enabled ? 1 : 0.5)
        .tappable(action: action)
        .disabled(!enabled)
        .animation(.settle, value: enabled)
    }

    @ViewBuilder
    private var Glyph: some View {
        if let icon {
            SourceIcon(icon, size: Layout.glyphWidth)
        } else if let systemImage {
            Image(systemName: systemImage)
                .font(.title3)
                .foregroundStyle(.secondary)
        }
    }
}
