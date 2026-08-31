//
//  TermsSheet.swift
//  aletheia
//
//  Created by Angelo Carasig on 31/8/2026.
//

import SwiftUI

struct TermsSheet: View {
    struct Term: Identifiable {
        let id = UUID()
        let title: String
        let detail: String

        init(_ title: String, _ detail: String) {
            self.title = title
            self.detail = detail
        }
    }

    let title: String
    let systemImage: String
    let summary: String
    let terms: [Term]
    let confirm: String
    var confirmIcon: String?
    var footnote: String?
    var onConfirm: () -> Void

    @Environment(\.dimensions) private var dimensions
    @Environment(\.dismiss) private var dismiss

    @State private var acknowledged: Set<Term.ID> = []

    private enum Layout {
        static let iconSize: CGFloat = 40
        static let borderOpacity: Double = 0.3
        static let settle: Animation = .smooth(duration: 0.2)
    }

    private var complete: Bool {
        acknowledged.count == terms.count
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(spacing: dimensions.spacing.space20) {
                        Header

                        VStack(spacing: dimensions.spacing.space12) {
                            ForEach(terms) { term in
                                Row(term)
                            }
                        }
                    }
                    .padding(.horizontal, dimensions.screenMargin)
                    .padding(.bottom, dimensions.spacing.space24)
                }

                VStack(spacing: dimensions.spacing.space8) {
                    if let footnote {
                        Text(footnote)
                            .font(.caption)
                            .foregroundStyle(.muted)
                            .multilineTextAlignment(.center)
                    }

                    Confirm
                }
                .padding(.horizontal, dimensions.screenMargin)
                .padding(.bottom, dimensions.spacing.space8)
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.large])
        .animation(Layout.settle, value: acknowledged)
    }

    private var Header: some View {
        VStack(spacing: dimensions.spacing.space12) {
            Image(systemName: systemImage)
                .font(.system(size: Layout.iconSize, weight: .light))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(.brand)

            Text(summary)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.vertical, dimensions.spacing.space24)
    }

    private func Row(_ term: Term) -> some View {
        let checked = acknowledged.contains(term.id)
        let tone: Palette.Tone = checked ? .success : .neutral

        return HStack(alignment: .top, spacing: dimensions.spacing.space12) {
            Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                .font(.title2)
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(tone.text)
                .contentTransition(.symbolEffect(.replace))

            VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                Text(term.title)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(.textPrimary)

                Text(term.detail)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(dimensions.spacing.space16)
        .background(
            tone.subtle,
            in: .rect(cornerRadius: dimensions.radius.radius16, style: .continuous)
        )
        .overlay {
            if checked {
                RoundedRectangle(cornerRadius: dimensions.radius.radius16, style: .continuous)
                    .strokeBorder(tone.text.opacity(Layout.borderOpacity), lineWidth: 1)
            }
        }
        .contentShape(.rect)
        .tappable {
            if checked {
                acknowledged.remove(term.id)
            } else {
                acknowledged.insert(term.id)
            }
        }
        .accessibilityAddTraits(checked ? .isSelected : [])
    }

    private var Confirm: some View {
        ActionSlab(icon: confirmIcon, label: confirm, tinted: complete) {
            guard complete else { return }
            dismiss()
            onConfirm()
        }
        .disabled(!complete)
    }
}

#Preview {
    Color.clear.sheet(isPresented: .constant(true)) {
        TermsSheet(
            title: "Before You Export",
            systemImage: "shippingbox",
            summary:
                "A backup carries your library, not the files behind it. Three things worth knowing.",
            terms: [
                .init(
                    "Images stay here",
                    "Covers and downloaded chapters aren't in the file. A restore fetches them again from your sources."
                ),
                .init(
                    "History follows your library",
                    "Reading history is saved per series, so anything you've removed from your library isn't included."
                ),
                .init(
                    "Restoring replaces everything",
                    "Restoring this file clears the library on that device first. It doesn't merge."
                ),
            ],
            confirm: "Export Library",
            confirmIcon: "square.and.arrow.up.on.square",
            onConfirm: {}
        )
    }
}
