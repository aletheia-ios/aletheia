//
//  BackupTermsSheet.swift
//  aletheia
//
//  Created by Angelo Carasig on 30/8/2026.
//

import SwiftUI

struct BackupTermsSheet: View {
    var onContinue: () -> Void

    @Environment(\.dimensions) private var dimensions
    @Environment(\.dismiss) private var dismiss

    @State private var acknowledged: Set<Term> = []

    private enum Term: Int, CaseIterable, Identifiable {
        case files
        case history
        case replaces

        var id: Int { rawValue }

        var title: String {
            switch self {
            case .files: "Images stay here"
            case .history: "History follows your library"
            case .replaces: "Restoring replaces everything"
            }
        }

        var detail: String {
            switch self {
            case .files:
                "Covers and downloaded chapters aren't in the file. A restore fetches them again from your sources."
            case .history:
                "Reading history is saved per series, so anything you've removed from your library isn't included."
            case .replaces:
                "Restoring this file clears the library on that device first. It doesn't merge."
            }
        }
    }

    private var complete: Bool {
        acknowledged.count == Term.allCases.count
    }

    private enum Layout {
        static let iconSize: CGFloat = 40
        static let borderOpacity: Double = 0.3
        static let settle: Animation = .smooth(duration: 0.2)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(spacing: dimensions.spacing.space20) {
                        Header

                        VStack(spacing: dimensions.spacing.space12) {
                            ForEach(Term.allCases) { term in
                                Row(term)
                            }
                        }
                    }
                    .padding(.horizontal, dimensions.screenMargin)
                    .padding(.bottom, dimensions.spacing.space24)
                }

                Continue
                    .padding(.horizontal, dimensions.screenMargin)
                    .padding(.bottom, dimensions.spacing.space8)
            }
            .navigationTitle("Before You Export")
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
            Image(systemName: "shippingbox")
                .font(.system(size: Layout.iconSize, weight: .light))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(.brand)

            Text("A backup carries your library, not the files behind it. Three things worth knowing.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.vertical, dimensions.spacing.space24)
    }

    private func Row(_ term: Term) -> some View {
        let checked = acknowledged.contains(term)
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
                acknowledged.remove(term)
            } else {
                acknowledged.insert(term)
            }
        }
        .accessibilityAddTraits(checked ? .isSelected : [])
    }

    private var Continue: some View {
        BackupActionSlab(
            icon: "square.and.arrow.up.on.square",
            label: "Export Library",
            tinted: complete
        ) {
            guard complete else { return }
            dismiss()
            onContinue()
        }
        .disabled(!complete)
    }
}

#Preview {
    Color.clear.sheet(isPresented: .constant(true)) {
        BackupTermsSheet(onContinue: {})
    }
}
