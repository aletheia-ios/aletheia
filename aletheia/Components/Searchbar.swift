//
//  Searchbar.swift
//  aletheia
//
//  Created by Angelo Carasig on 5/8/2026.
//

import SwiftUI

struct Searchbar: View {
    @Environment(\.dimensions) private var dimensions
    @FocusState private var focused: Bool

    private enum Motion {
        static let settle: Animation = .snappy(duration: 0.3)
        static let reveal: AnyTransition = .scale(scale: 0.6, anchor: .leading)
            .combined(with: .opacity)
    }

    enum Style {
        case glass
        case inline
    }

    @Binding var searchText: String
    var placeholder: String = "Search"
    var style: Style = .glass

    var body: some View {
        Group {
            switch style {
            case .glass:
                GlassEffectContainer(spacing: dimensions.spacing.space4) { Bar }
            case .inline:
                Bar
            }
        }
        .animation(Motion.settle, value: searchText.isEmpty)
    }

    private var Bar: some View {
        HStack(spacing: dimensions.spacing.space8) {
            Field

            if !searchText.isEmpty {
                Clear
                    .transition(Motion.reveal)
            }
        }
    }
}

// MARK: - Field

extension Searchbar {
    @ViewBuilder
    fileprivate var Field: some View {
        switch style {
        case .inline:
            Input
        case .glass:
            Input.glassEffect(.regular.interactive(), in: .capsule)
        }
    }

    fileprivate var Input: some View {
        HStack(spacing: dimensions.spacing.space8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.muted)

            TextField(placeholder, text: $searchText)
                .focused($focused)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .submitLabel(.search)
        }
        .padding(.horizontal, style == .inline ? 0 : dimensions.spacing.space16)
        .frame(minHeight: dimensions.touchTarget)
        .contentShape(style == .inline ? AnyShape(.rect) : AnyShape(.capsule))
        .onTapGesture { focused = true }
        .scrollDismissesKeyboard(.immediately)
    }

    @ViewBuilder
    fileprivate var Clear: some View {
        switch style {
        case .inline:
            Image(systemName: "xmark.circle.fill")
                .font(.system(size: dimensions.size.icon16))
                .foregroundStyle(.tertiary)
                .contentShape(.circle)
                .tappable { searchText = "" }
                .accessibilityLabel("Clear search")
        case .glass:
            Image(systemName: "xmark")
                .font(.system(size: dimensions.size.icon16, weight: .semibold))
                .frame(width: dimensions.touchTarget, height: dimensions.touchTarget)
                .glassEffect(.regular.interactive(), in: .circle)
                .contentShape(.circle)
                .tappable { searchText = "" }
                .accessibilityLabel("Clear search")
        }
    }
}
