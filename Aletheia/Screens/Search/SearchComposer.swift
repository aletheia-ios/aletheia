//
//  SearchComposer.swift
//  Aletheia
//
//  Created by Angelo Carasig on 19/10/2026.
//

import SwiftUI

struct SearchComposer: View {
    @Binding var text: String
    let prompt: LocalizedStringKey
    var focused: FocusState<Bool>.Binding
    var style: Style = .search
    var onSubmit: () -> Void = {}

    @Environment(\.dimensions) private var dimensions
    @State private var sends = 0

    enum Style {
        case search
        case compose
    }

    private enum Layout {
        static let lines = 4
        static let composeLines = 8
        static let expandedHeight: CGFloat = 100
    }

    private var expanded: Bool { style == .compose && focused.wrappedValue }

    var body: some View {
        HStack(alignment: expanded ? .top : .center, spacing: dimensions.spacing.space8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.muted)
                .accessibilityHidden(true)

            TextField(prompt, text: $text, axis: .vertical)
                .lineLimit(1...(style == .compose ? Layout.composeLines : Layout.lines))
                .frame(minHeight: expanded ? Layout.expandedHeight : nil, alignment: .topLeading)
                .focused(focused)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .accessibilityAddTraits(.isSearchField)

            if !text.isEmpty {
                switch style {
                case .search:
                    Clear
                case .compose:
                    Send
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .transition(.scale.combined(with: .opacity))
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .animation(.settle, value: text.isEmpty)
        .padding(.horizontal, dimensions.spacing.space12)
        .padding(.vertical, dimensions.spacing.space16)
        .background(
            .surface, in: .rect(cornerRadius: dimensions.radius.radius12, style: .continuous)
        )
        .animation(.settle, value: expanded)
        .sensoryFeedback(.impact(weight: .medium), trigger: sends)
        .onKeyPress(.escape) {
            text = ""
            return .handled
        }
        .onChange(of: text) { old, new in
            guard new.contains(where: \.isNewline) else { return }
            let typedReturn = new.count == old.count + 1
            text = new.split(whereSeparator: \.isNewline).joined(separator: typedReturn ? "" : " ")
            guard typedReturn else { return }
            focused.wrappedValue = false
            onSubmit()
        }
    }

    private var Clear: some View {
        Image(systemName: "xmark.circle.fill")
            .foregroundStyle(.muted)
            .frame(minWidth: dimensions.touchTarget, minHeight: dimensions.touchTarget)
            .contentShape(.rect)
            .tappable {
                text = ""
                focused.wrappedValue = true
            }
            .accessibilityLabel("Clear")
            .padding(-dimensions.spacing.space12)
    }

    private var Send: some View {
        Image(systemName: "arrow.right")
            .font(.subheadline.weight(.bold))
            .foregroundStyle(Palette.onBrand)
            .frame(width: dimensions.size.icon32, height: dimensions.size.icon32)
            .background(.brand, in: .circle)
            .tappable {
                focused.wrappedValue = false
                sends += 1
                onSubmit()
            }
            .accessibilityLabel("Search")
    }
}
