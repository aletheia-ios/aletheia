//
//  TranslationEngineSwitcher.swift
//  aletheia
//
//  Created by Angelo Carasig on 1/9/2026.
//

import SwiftUI

struct TranslationEngineSwitcher: View {
    @Binding var engine: TranslationEngine
    var onSelect: (TranslationEngine) -> Void

    @Environment(\.dimensions) private var dimensions
    @Environment(\.dismiss) private var dismiss

    private enum Layout {
        static let glyphWidth: CGFloat = 28
        static let glyphHeight: CGFloat = 22
        static let markerSize: CGFloat = 8
        static let tintOpacity: Double = 0.3
        static let rowSpacing: CGFloat = 8
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                GlassEffectContainer(spacing: dimensions.spacing.space4) {
                    VStack(spacing: Layout.rowSpacing) {
                        ForEach(TranslationEngine.allCases) { option in
                            Row(option)
                        }
                    }
                }
                .padding(.horizontal, dimensions.screenMargin)
                .padding(.vertical, dimensions.spacing.space8)
            }
            .scrollContentBackground(.hidden)
            .navigationTitle("Translate With")
            .navigationSubtitle(engine.detail)
            .navigationBarTitleDisplayMode(.inline)
            .containerBackground(.clear, for: .navigation)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                        .labelStyle(.iconOnly)
                }
            }
        }
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
        .environment(\.colorScheme, .dark)
        .animation(.settle, value: engine)
    }

    private func Row(_ option: TranslationEngine) -> some View {
        let current = option == engine

        return HStack(spacing: dimensions.spacing.space12) {
            Glyph(option)
                .frame(width: Layout.glyphWidth)

            VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                Text(option.label)
                    .font(.subheadline)
                    .fontWeight(current ? .semibold : .regular)

                Text(option.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: dimensions.spacing.space8)

            Circle()
                .fill(current ? Palette.brand : .clear)
                .frame(width: Layout.markerSize, height: Layout.markerSize)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(dimensions.spacing.space12)
        .glassEffect(
            current
                ? .regular.tint(Palette.brand.opacity(Layout.tintOpacity)).interactive()
                : .regular.interactive(),
            in: .rect(cornerRadius: dimensions.radius.radius16)
        )
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(current ? .isSelected : [])
        .tappable {
            guard !current else {
                dismiss()
                return
            }

            onSelect(option)
            dismiss()
        }
    }

    @ViewBuilder
    private func Glyph(_ option: TranslationEngine) -> some View {
        if let icon = option.icon {
            Image(ImageResource(name: icon, bundle: .main))
                .resizable()
                .scaledToFit()
                .frame(height: Layout.glyphHeight)
        } else {
            Image(systemName: option.symbol)
                .font(.title3)
        }
    }
}
