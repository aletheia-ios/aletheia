//
//  LibraryActions.swift
//  Aletheia
//
//  Created by Angelo Carasig on 8/8/2026.
//

import SwiftUI

struct LibraryActions: View {
    @Environment(\.dimensions) private var dimensions

    var onFilter: () -> Void
    var filtered = false

    private enum Layout {
        static let dot: CGFloat = 12
        static let dotBorder: CGFloat = 1.5
    }

    var body: some View {
        Image(.filter)
            .renderingMode(.template)
            .font(.system(size: dimensions.size.icon20, weight: .medium))
            .frame(width: dimensions.size.controlL, height: dimensions.size.controlL)
            .glassEffect(.regular.interactive(), in: .circle)
            .overlay(alignment: .topTrailing) {
                if filtered {
                    Dot
                }
            }
            .contentShape(.circle)
            .tappable(action: onFilter)
            .accessibilityLabel("Library filters")
    }

    private var Dot: some View {
        Circle()
            .fill(.danger)
            .frame(width: Layout.dot, height: Layout.dot)
            .overlay {
                Circle().strokeBorder(Color.background, lineWidth: Layout.dotBorder)
            }
            .transition(.scale.combined(with: .opacity))
            .accessibilityLabel("Filters applied")
    }
}

struct LibraryFooterButton: View {
    @Environment(\.dimensions) private var dimensions

    let systemImage: String
    let label: LocalizedStringKey
    var action: () -> Void

    private enum Layout {
        static let swapSpeed = 2.0
    }

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: dimensions.size.icon20, weight: .medium))
            .contentTransition(.symbolEffect(.replace, options: .speed(Layout.swapSpeed)))
            .frame(width: dimensions.size.controlL, height: dimensions.size.controlL)
            .glassEffect(.regular.interactive(), in: .circle)
            .contentShape(.circle)
            .tappable(action: action)
            .accessibilityLabel(label)
    }
}
