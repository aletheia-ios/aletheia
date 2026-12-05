//
//  DetailsEdit.swift
//  Aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import SwiftUI

struct DetailsEdit: View {
    let titles: [DetailsTitles.Title]
    let synopses: [Synopsis]
    let metadata: [Metadata]
    let isSaving: Bool
    var onSetTitle: (Int64?) -> Void
    var onSetSynopsis: (Int64?) -> Void
    var onSetClassification: (Int64?) -> Void
    var onSetPublication: (Int64?) -> Void

    @Environment(\.dimensions) private var dimensions
    @Environment(\.dismiss) private var dismiss

    @State private var field: Field = .title
    @State private var stagedTitle: Int64?
    @State private var stagedSynopsis: Int64?
    @State private var stagedClassification: Int64?
    @State private var stagedPublication: Int64?
    @State private var touched = false
    @State private var lastPicked: [Field: Int64] = [:]
    @State private var toggles = 0
    @State private var choices = 0
    @State private var fieldTaps = 0
    @State private var cancels = 0
    @State private var saves = 0

    init(
        titles: [DetailsTitles.Title],
        synopses: [Synopsis],
        metadata: [Metadata],
        isSaving: Bool,
        onSetTitle: @escaping (Int64?) -> Void,
        onSetSynopsis: @escaping (Int64?) -> Void,
        onSetClassification: @escaping (Int64?) -> Void,
        onSetPublication: @escaping (Int64?) -> Void
    ) {
        self.titles = titles
        self.synopses = synopses
        self.metadata = metadata
        self.isSaving = isSaving
        self.onSetTitle = onSetTitle
        self.onSetSynopsis = onSetSynopsis
        self.onSetClassification = onSetClassification
        self.onSetPublication = onSetPublication
        _stagedTitle = State(initialValue: titles.first(where: \.isPreferred)?.id)
        _stagedSynopsis = State(initialValue: synopses.first(where: \.isPreferred)?.id)
        _stagedClassification = State(initialValue: metadata.first(where: \.isClassification)?.id)
        _stagedPublication = State(initialValue: metadata.first(where: \.isPublication)?.id)
    }

    private enum Layout {
        static let iconSize: CGFloat = 22
        static let fillOpacity: Double = 0.1
        static let tintOpacity: Double = 0.3
        static let savingOpacity: Double = 0.6
        static let dimmedOpacity: Double = 0.4
        static let synopsisLines = 6
        static let settle: Animation = .smooth(duration: 0.2)
    }

    private enum Field: String, CaseIterable, Identifiable {
        case title = "Title"
        case synopsis = "Synopsis"
        case rating = "Rating"
        case status = "Publication"

        var id: Self { self }
    }

    private var explanation: String {
        switch field {
        case .title: "Shown in your library and search."
        case .synopsis: "Pick which source's description to show."
        case .rating: "Which source decides whether this is blurred behind the adult filter."
        case .status: "Whether this is still running. Trackers usually know best."
        }
    }

    private var selection: Int64? {
        switch field {
        case .title: stagedTitle
        case .synopsis: stagedSynopsis
        case .rating: stagedClassification
        case .status: stagedPublication
        }
    }

    private var isAutomatic: Bool {
        selection == nil
    }

    private var hasOptions: Bool {
        switch field {
        case .title: !titles.isEmpty
        case .synopsis: !synopses.isEmpty
        case .rating, .status: !metadata.isEmpty
        }
    }

    private var stored: Int64? {
        switch field {
        case .title: titles.first(where: \.isPreferred)?.id
        case .synopsis: synopses.first(where: \.isPreferred)?.id
        case .rating: metadata.first(where: \.isClassification)?.id
        case .status: metadata.first(where: \.isPublication)?.id
        }
    }

    private var firstAvailable: Int64? {
        switch field {
        case .title: titles.first?.id
        case .synopsis: synopses.first?.id
        case .rating, .status: metadata.first?.id
        }
    }

    private func stage(_ id: Int64?) {
        switch field {
        case .title: stagedTitle = id
        case .synopsis: stagedSynopsis = id
        case .rating: stagedClassification = id
        case .status: stagedPublication = id
        }
    }

    private var automatic: Binding<Bool> {
        Binding(
            get: { selection == nil },
            set: { on in
                touched = true
                toggles += 1
                if on {
                    if let selection { lastPicked[field] = selection }
                    stage(nil)
                } else {
                    stage(lastPicked[field] ?? stored ?? firstAvailable)
                }
            }
        )
    }

    private var changed: Bool {
        stagedTitle != titles.first(where: \.isPreferred)?.id
            || stagedSynopsis != synopses.first(where: \.isPreferred)?.id
            || stagedClassification != metadata.first(where: \.isClassification)?.id
            || stagedPublication != metadata.first(where: \.isPublication)?.id
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker(
                    "Field",
                    selection: Binding(
                        get: { field },
                        set: { picked in
                            fieldTaps += 1
                            field = picked
                        }
                    )
                ) {
                    ForEach(Field.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, dimensions.screenMargin)
                .padding(.bottom, dimensions.spacing.space12)

                Rows
            }
            .navigationTitle("Edit Details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") {
                        cancels += 1
                        dismiss()
                    }
                    .disabled(isSaving)
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        if stagedTitle != titles.first(where: \.isPreferred)?.id {
                            onSetTitle(stagedTitle)
                        }
                        if stagedSynopsis != synopses.first(where: \.isPreferred)?.id {
                            onSetSynopsis(stagedSynopsis)
                        }
                        if stagedClassification != metadata.first(where: \.isClassification)?.id {
                            onSetClassification(stagedClassification)
                        }
                        if stagedPublication != metadata.first(where: \.isPublication)?.id {
                            onSetPublication(stagedPublication)
                        }

                        saves += 1
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(!changed || isSaving)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .sensoryFeedback(.impact(weight: .light), trigger: toggles)
        .sensoryFeedback(.impact(weight: .light), trigger: choices)
        .sensoryFeedback(.impact(weight: .light), trigger: fieldTaps)
        .sensoryFeedback(.impact(weight: .light), trigger: cancels)
        .sensoryFeedback(.success, trigger: saves)
        .onChange(of: titles) { _, latest in
            guard !touched else { return }
            stagedTitle = latest.first(where: \.isPreferred)?.id
        }
        .onChange(of: synopses) { _, latest in
            guard !touched else { return }
            stagedSynopsis = latest.first(where: \.isPreferred)?.id
        }
        .onChange(of: metadata) { _, latest in
            guard !touched else { return }
            stagedClassification = latest.first(where: \.isClassification)?.id
            stagedPublication = latest.first(where: \.isPublication)?.id
        }
    }
}

extension DetailsEdit {
    private var Rows: some View {
        ScrollView {
            Text(explanation)
                .font(.footnote)
                .foregroundStyle(.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, dimensions.screenMargin)
                .padding(.bottom, dimensions.spacing.space12)

            GlassEffectContainer(spacing: dimensions.spacing.space8) {
                VStack(spacing: dimensions.spacing.space20) {
                    if hasOptions { AutomaticCard }

                    LazyVStack(spacing: dimensions.spacing.space8) {
                        switch field {
                        case .title:
                            Titles
                        case .synopsis:
                            Synopses
                        case .rating:
                            Suppliers(.rating, staged: stagedClassification) {
                                stagedClassification = $0
                            }
                        case .status:
                            Suppliers(.status, staged: stagedPublication) { stagedPublication = $0 }
                        }
                    }
                }
                .id(field)
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.bottom, dimensions.spacing.space24)
        }
        .opacity(isSaving ? Layout.savingOpacity : 1)
        .animation(Layout.settle, value: selection)
        .animation(Layout.settle, value: field)
        .animation(Layout.settle, value: isAutomatic)
    }

    @ViewBuilder
    private var Titles: some View {
        if titles.isEmpty {
            Empty("No alternative titles stored")
        } else {
            ForEach(titles) { title in
                let staged = stagedTitle == title.id

                Row(preferred: staged, icon: title.sourceIcon) {
                    Text(title.value)
                        .font(.subheadline)
                        .fontWeight(staged ? .semibold : .regular)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .multilineTextAlignment(.leading)
                } action: {
                    stagedTitle = title.id
                }
            }
        }
    }

    @ViewBuilder
    private var Synopses: some View {
        if synopses.isEmpty {
            Empty("No descriptions stored")
        } else {
            ForEach(synopses) { synopsis in
                let staged = stagedSynopsis == synopsis.id

                Row(preferred: staged, icon: synopsis.sourceIcon) {
                    VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                        Source(synopsis.sourceName, preferred: staged)

                        Text(synopsis.text.toSynopsis(links: false))
                            .font(.caption)
                            .foregroundStyle(.muted)
                            .lineLimit(Layout.synopsisLines)
                            .multilineTextAlignment(.leading)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } action: {
                    stagedSynopsis = synopsis.id
                }
            }
        }
    }

    @ViewBuilder
    private func Suppliers(
        _ answering: Field,
        staged current: Int64?,
        select: @escaping (Int64) -> Void
    ) -> some View {
        if metadata.isEmpty {
            Empty("No sources to take this from")
        } else {
            ForEach(metadata) { entry in
                let staged = current == entry.id

                Row(preferred: staged, icon: entry.sourceIcon) {
                    VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
                        Source(entry.sourceName, preferred: staged, detached: entry.detached)

                        if answering == .rating {
                            #if DEBUG
                                if let shown = DemoMode.visibleClassification(entry.classification)
                                {
                                    Badge(text: shown.label, tone: shown.tone)
                                }
                            #else
                                Badge(
                                    text: entry.classification.label,
                                    tone: entry.classification.tone
                                )
                            #endif
                        } else {
                            Badge(text: entry.publication.label, tone: entry.publication.tone)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } action: {
                    select(entry.id)
                }
            }
        }
    }

    private func Source(_ name: String?, preferred: Bool, detached: Bool = false) -> some View {
        Text(detached ? "\(name ?? "Unknown Source") (removed)" : (name ?? "Unknown Source"))
            .font(.subheadline)
            .fontWeight(preferred ? .semibold : .medium)
    }

    private var AutomaticCard: some View {
        Toggle(isOn: automatic) {
            VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                Text("Automatic")
                    .font(.subheadline)

                Text("Decided by source priority, and follows it as your sources change")
                    .font(.caption)
                    .foregroundStyle(.muted)
                    .multilineTextAlignment(.leading)
            }
        }
        .tint(.brand)
        .padding(dimensions.spacing.space12)
        .glassEffect(
            isAutomatic
                ? .regular.tint(Palette.brand.opacity(Layout.tintOpacity))
                : .regular,
            in: .rect(cornerRadius: dimensions.radius.radius16)
        )
    }

    private func Row(
        preferred: Bool,
        icon: Artwork?,
        @ViewBuilder content: () -> some View,
        action: @escaping () -> Void
    ) -> some View {
        HStack(alignment: .top, spacing: dimensions.spacing.space12) {
            Icon(icon)
            content()

            if preferred {
                Image(systemName: "checkmark.circle.fill")
                    .font(.footnote)
                    .foregroundStyle(.brand)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .opacity(isAutomatic ? Layout.dimmedOpacity : 1)
        .padding(dimensions.spacing.space12)
        .glassEffect(
            preferred
                ? .regular.tint(Palette.brand.opacity(Layout.tintOpacity))
                : .regular.interactive(),
            in: .rect(cornerRadius: dimensions.radius.radius16)
        )
        .contentShape(.rect)
        .accessibilityAddTraits(preferred ? .isSelected : [])
        .tappable {
            guard !preferred else { return }
            touched = true
            choices += 1
            action()
        }
        .disabled(isAutomatic)
    }

    @ViewBuilder
    private func Icon(_ icon: Artwork?) -> some View {
        SourceIcon(icon, size: Layout.iconSize)
    }

    private func Empty(_ message: String) -> some View {
        Text(message)
            .font(.subheadline)
            .foregroundStyle(.muted)
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.vertical, dimensions.spacing.space32)
    }
}

extension DetailsEdit {
    typealias Synopsis = DetailsComposer.Series.Synopsis

    typealias Metadata = DetailsComposer.Series.Metadata
}
