//
//  SearchHandoff.swift
//  aletheia
//
//  Created by Angelo Carasig on 17/9/2026.
//

import SwiftUI

struct SearchHandoff: View {
    let text: String
    var icon: String = "globe"
    var tint: Color? = nil
    var label: (String) -> String
    var onSelect: (String) -> Void

    @Environment(\.dimensions) private var dimensions

    var body: some View {
        HStack(spacing: dimensions.spacing.space12) {
            Image(systemName: icon)
                .font(.subheadline.weight(.semibold))

            Text(label(text))
                .font(.subheadline)
                .fontWeight(.medium)
                .lineLimit(2)
                .multilineTextAlignment(.leading)

            Spacer(minLength: 0)

            Image(systemName: "chevron.right")
                .font(.caption.weight(.bold))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, dimensions.spacing.space16)
        .padding(.vertical, dimensions.spacing.space12)
        .frame(minHeight: dimensions.touchTarget)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(glass, in: .rect(cornerRadius: dimensions.radius.radius16))
        .contentShape(.rect)
        .tappable { onSelect(text) }
    }

    private var glass: Glass {
        guard let tint else { return .regular.interactive() }
        return .regular.tint(tint).interactive()
    }
}
