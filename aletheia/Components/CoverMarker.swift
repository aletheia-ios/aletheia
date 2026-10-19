//
//  CoverMarker.swift
//  aletheia
//
//  Created by Angelo Carasig on 19/10/2026.
//

import SwiftUI

struct CoverMarker: View {
    var systemImage = "checkmark.circle.fill"
    var tint: Color = Palette.success
    var font: Font = .title2
    var identifier = ""

    @Environment(\.dimensions) private var dimensions

    private enum Layout {
        static let scrimOpacity: Double = 0.55
    }

    var body: some View {
        Color.black.opacity(Layout.scrimOpacity)
            .overlay(alignment: .topTrailing) {
                Image(systemName: systemImage)
                    .font(font)
                    .foregroundStyle(tint)
                    .padding(dimensions.spacing.space8)
                    .accessibilityIdentifier(identifier)
            }
    }
}
