//
//  DetailsTitleCasing.swift
//  aletheia
//
//  Created by Angelo Carasig on 5/9/2026.
//

import SwiftUI

struct DetailsTitleCasing: View {
    let title: DetailsTitles.Title
    let isSaving: Bool
    var onApply: (String) -> Void

    @Environment(\.dimensions) private var dimensions
    @Environment(\.dismiss) private var dismiss

    @State private var draft: String
    @State private var applied = 0

    init(
        title: DetailsTitles.Title,
        isSaving: Bool,
        onApply: @escaping (String) -> Void
    ) {
        self.title = title
        self.isSaving = isSaving
        self.onApply = onApply
        _draft = State(initialValue: TitleCasing.suggestion(for: title.value))
    }

    private enum Layout {
        static let savingOpacity: Double = 0.6
        static let settle: Animation = .smooth(duration: 0.2)
    }

    private var valid: Bool {
        draft.lowercased() == title.value.lowercased()
    }

    private var changed: Bool {
        draft != title.value
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: dimensions.spacing.space20) {
                Explanation

                GlassEffectContainer(spacing: dimensions.spacing.space8) {
                    VStack(spacing: dimensions.spacing.space8) {
                        Card(
                            "Before", value: title.value, against: draft,
                            base: Palette.muted, tint: Palette.textPrimary)

                        Card(
                            "After", value: draft, against: title.value,
                            base: Palette.textPrimary, tint: Palette.brandText)
                    }
                }

                Editor
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.bottom, dimensions.spacing.space24)
        }
        .navigationTitle("Adjust Capitalisation")
        .navigationBarTitleDisplayMode(.inline)
        .opacity(isSaving ? Layout.savingOpacity : 1)
        .animation(Layout.settle, value: valid)
        .sensoryFeedback(.success, trigger: applied)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Apply") {
                    applied += 1
                    onApply(draft)
                    dismiss()
                }
                .fontWeight(.semibold)
                .disabled(!valid || !changed || isSaving)
            }
        }
    }

    private var Explanation: some View {
        Text(
            "The first source to send a title decides its casing. Capitalisation set here is not overwritten."
        )
        .font(.footnote)
        .foregroundStyle(.muted)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func Card(
        _ label: String,
        value: String,
        against other: String,
        base: Color,
        tint: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
            Text(label.uppercased())
                .font(.caption2)
                .fontWeight(.semibold)
                .foregroundStyle(.muted)

            Marked(value, against: other, base: base, tint: tint)
                .font(.subheadline)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(dimensions.spacing.space12)
        .glassEffect(.regular, in: .rect(cornerRadius: dimensions.radius.radius16))
    }

    private func Marked(
        _ value: String,
        against other: String,
        base: Color,
        tint: Color
    ) -> Text {
        guard value.count == other.count else {
            return Text(value).foregroundStyle(base)
        }

        return zip(value, other).reduce(Text("")) { text, pair in
            Text("\(text)\(Text(String(pair.0)).foregroundStyle(pair.0 == pair.1 ? base : tint))")
        }
    }

    private var Editor: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
            TextField("Title", text: $draft, axis: .vertical)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .font(.subheadline)
                .foregroundStyle(.textPrimary)
                .padding(dimensions.spacing.space12)
                .glassEffect(.regular, in: .rect(cornerRadius: dimensions.radius.radius16))
                .disabled(isSaving)

            Text(hint)
                .font(.caption)
                .foregroundStyle(valid ? Palette.muted : Palette.dangerText)
        }
    }

    private var hint: String {
        if !valid {
            "That's more than a casing change."
        } else if !changed {
            "Already matches the suggestion."
        } else {
            "Only the capitalisation can change."
        }
    }
}

private enum Sample {
    static let lower = DetailsTitles.Title(
        id: 1, value: "rent-a-girlfriend", sourceName: "MangaDex", sourceIcon: .mangaDex,
        isPreferred: true)

    static let shouting = DetailsTitles.Title(
        id: 2,
        value: "TSUIHOU-KEI NO AKUYAKU PARTY NO LEADER NI TENSEI SHITA NODE",
        sourceName: "MangaFire", sourceIcon: .mangaFire, isPreferred: false)

    static let settled = DetailsTitles.Title(
        id: 3, value: "Solo Leveling", sourceName: "MangaDex", sourceIcon: .mangaDex,
        isPreferred: false)
}

#Preview("Lowercase") {
    NavigationStack {
        DetailsTitleCasing(title: Sample.lower, isSaving: false, onApply: { _ in })
    }
}

#Preview("Shouting") {
    NavigationStack {
        DetailsTitleCasing(title: Sample.shouting, isSaving: false, onApply: { _ in })
    }
}

#Preview("Nothing to change") {
    NavigationStack {
        DetailsTitleCasing(title: Sample.settled, isSaving: false, onApply: { _ in })
    }
}

#Preview("Saving") {
    NavigationStack {
        DetailsTitleCasing(title: Sample.lower, isSaving: true, onApply: { _ in })
    }
}
