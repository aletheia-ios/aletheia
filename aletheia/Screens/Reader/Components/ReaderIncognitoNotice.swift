//
//  ReaderIncognitoNotice.swift
//  aletheia
//
//  Created by Angelo Carasig on 17/9/2026.
//

import SwiftUI

struct ReaderIncognitoNotice: View {
    let mode: IncognitoMode

    @Environment(\.dimensions) private var dimensions

    private enum Layout {
        static let tintOpacity: Double = 0.72
    }

    var body: some View {
        HStack(spacing: dimensions.spacing.space12) {
            Image(systemName: mode.symbol)
                .font(.body.weight(.semibold))

            VStack(alignment: .leading, spacing: 0) {
                Text("Incognito")
                    .font(.subheadline.weight(.semibold))

                Text(mode.status)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.leading, dimensions.spacing.space16)
        .padding(.trailing, dimensions.spacing.space20)
        .padding(.vertical, dimensions.spacing.space8)
        .frame(minHeight: dimensions.touchTarget)
        .glassEffect(.regular.tint(.black.opacity(Layout.tintOpacity)), in: .capsule)
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .combine)
    }
}
