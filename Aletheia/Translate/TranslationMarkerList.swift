//
//  TranslationMarkerList.swift
//  Aletheia
//
//  Created by Angelo Carasig on 1/9/2026.
//

import SwiftUI

struct TranslationMarkerList: View {
    let markers: [TranslationStore.Placed]
    var onSelect: (TranslationStore.Placed) -> Void

    @Environment(\.dimensions) private var dimensions
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Layout {
        static let indexWidth: CGFloat = 44
        static let fillOpacity: Double = 0.1
    }

    private var subtitle: Text {
        Text("^[\(markers.count) bubble](inflect: true) in this chapter")
    }

    var body: some View {
        NavigationStack {
            Group {
                if markers.isEmpty {
                    UnavailableView("No Translations Yet", systemImage: "character.bubble") {
                        Text("Draw around a speech bubble and it will be listed here.")
                    }
                } else {
                    List {
                        ForEach(markers) { marker in
                            Row(marker)
                                .contentShape(.rect)
                                .tappable {
                                    onSelect(marker)
                                    dismiss()
                                }
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                }
            }
            .navigationTitle("Translations")
            .navigationSubtitle(subtitle)
            .navigationBarTitleDisplayMode(.inline)
            .containerBackground(.clear, for: .navigation)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                        .labelStyle(.iconOnly)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .environment(\.colorScheme, .dark)
    }
}

extension TranslationMarkerList {
    fileprivate func Row(_ marker: TranslationStore.Placed) -> some View {
        HStack(spacing: dimensions.spacing.space12) {
            Text("\(marker.page.index + 1)")
                .font(.caption)
                .fontWeight(.semibold)
                .monospacedDigit()
                .foregroundStyle(.muted)
                .frame(width: Layout.indexWidth, alignment: .leading)

            Summary(marker.droplet)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, dimensions.spacing.space4)
        .listRowBackground(Color.clear)
    }

    @ViewBuilder
    fileprivate func Summary(_ droplet: Droplet) -> some View {
        switch droplet.phase {
        case .done(let text):
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.textPrimary)
                .lineLimit(2)

        case .read:
            Text(droplet.text ?? "")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(2)

        case .reading, .translating:
            Label(
                droplet.translates ? "Translating" : "Reading",
                systemImage: "progress.indicator"
            )
            .font(.subheadline)
            .foregroundStyle(.muted)
            .symbolEffect(.rotate, options: .repeat(.continuous), isActive: !reduceMotion)

        case .blank:
            Label("No text found", systemImage: "text.badge.xmark")
                .font(.subheadline)
                .foregroundStyle(.muted)

        case .unavailable(let language):
            Label(
                language.map { "\($0) isn't downloaded" } ?? "Language not recognised",
                systemImage: "questionmark.bubble"
            )
            .font(.subheadline)
            .foregroundStyle(.muted)

        case .failed(let error):
            Label(error.sentence, systemImage: error.glyph)
                .font(.subheadline)
                .foregroundStyle(.danger)
        }
    }
}
