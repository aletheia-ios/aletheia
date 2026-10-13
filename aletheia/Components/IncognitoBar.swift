//
//  IncognitoBar.swift
//  aletheia
//
//  Created by Angelo Carasig on 10/10/2026.
//

import SwiftUI

struct IncognitoBar: View {
    @AppStorage(ReaderSettings.incognitoModeKey) private var mode: IncognitoMode = .off

    @Environment(\.dimensions) private var dimensions

    private enum Layout {
        static let pillOpacity: Double = 0.12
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
            .lineLimit(1)

            Spacer(minLength: dimensions.spacing.space8)

            Text("Turn Off")
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, dimensions.spacing.space12)
                .padding(.vertical, dimensions.spacing.space4)
                .background(.primary.opacity(Layout.pillOpacity), in: .capsule)
                .tappable { mode = .off }
        }
        .padding(.horizontal, dimensions.spacing.space16)
    }
}
