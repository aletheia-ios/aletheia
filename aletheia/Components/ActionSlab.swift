//
//  ActionSlab.swift
//  aletheia
//
//  Created by Angelo Carasig on 18/8/2026.
//

import SwiftUI

struct ActionSlab: View {
    let icon: String?
    let label: String
    var tinted: Bool = true
    var isLoading: Bool = false
    let action: () -> Void

    @Environment(\.dimensions) private var dimensions
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled

    private enum Layout {
        static let height: CGFloat = 64
        static let disabledOpacity: Double = 0.35
    }

    private var muted: Bool {
        isLoading || !isEnabled
    }

    var body: some View {
        HStack(spacing: dimensions.spacing.space12) {
            if isLoading {
                Spinner()
                    .font(.title2)
                    .transition(reduceMotion ? .opacity : AnyTransition(.symbolEffect(.drawOn)))
            } else if let icon {
                Image(systemName: icon)
                    .font(.title2)
                    .transition(reduceMotion ? .opacity : AnyTransition(.symbolEffect(.drawOn)))
            }

            Text(label)
                .font(.headline)
        }
        .foregroundStyle(muted ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
        .frame(maxWidth: .infinity)
        .frame(height: Layout.height)
        .glassEffect(
            tinted ? .regular.tint(Palette.brand.opacity(0.35)).interactive() : .regular,
            in: .rect(cornerRadius: dimensions.radius.radius20, style: .continuous)
        )
        .opacity(isEnabled ? 1 : Layout.disabledOpacity)
        .contentShape(.rect)
        .tappable(action: action)
        .disabled(isLoading)
    }
}
