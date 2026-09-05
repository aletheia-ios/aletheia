//
//  DetailsTitles.swift
//  aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import SwiftUI
import UIKit

struct DetailsTitles: View {
    let titles: [Title]
    let isSaving: Bool
    var onSetPreferred: (Int64?) -> Void
    var onSearch: (String) -> Void
    var onRecase: (Int64, String) -> Void

    @Environment(\.dimensions) private var dimensions
    @Environment(\.dismiss) private var dismiss

    @State private var staged: Int64?
    @State private var touched = false
    @State private var copies = 0
    @State private var lastPicked: Int64?
    @State private var editing: Title?
    @State private var detent: PresentationDetent = .medium
    @State private var scrolled = false
    @State private var position = ScrollPosition(idType: Int64.self)

    init(
        titles: [Title],
        isSaving: Bool,
        onSetPreferred: @escaping (Int64?) -> Void,
        onSearch: @escaping (String) -> Void,
        onRecase: @escaping (Int64, String) -> Void
    ) {
        self.titles = titles
        self.isSaving = isSaving
        self.onSetPreferred = onSetPreferred
        self.onSearch = onSearch
        self.onRecase = onRecase

        let current = titles.first(where: \.isPreferred)?.id
        _staged = State(initialValue: current)
        _lastPicked = State(initialValue: current)
    }

    private enum Layout {
        static let iconSize: CGFloat = 22
        static let fillOpacity: Double = 0.1
        static let tintOpacity: Double = 0.3
        static let savingOpacity: Double = 0.6
        static let dimmedOpacity: Double = 0.4
        static let settle: Animation = .smooth(duration: 0.2)
    }

    private var sourceCount: Int {
        Set(titles.compactMap(\.sourceName)).count
    }

    private var preferred: Int64? {
        titles.first(where: \.isPreferred)?.id
    }

    private var changed: Bool {
        staged != preferred
    }

    private var isAutomatic: Bool {
        staged == nil
    }

    private var automatic: Binding<Bool> {
        Binding(
            get: { staged == nil },
            set: { on in
                touched = true
                if on {
                    lastPicked = staged ?? lastPicked
                    staged = nil
                } else {
                    staged = lastPicked ?? preferred ?? titles.first?.id
                }
            }
        )
    }

    var body: some View {
        NavigationStack {
            Content
                .navigationTitle("Titles")
                .navigationSubtitle(
                    "^[\(titles.count) title](inflect: true) · ^[\(sourceCount) source](inflect: true)"
                )
                .navigationBarTitleDisplayMode(.inline)
                .navigationDestination(item: $editing) { title in
                    DetailsTitleCasing(title: title, isSaving: isSaving) { value in
                        onRecase(title.id, value)
                    }
                }
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Cancel") { dismiss() }
                            .disabled(isSaving)
                    }

                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Done") {
                            if changed { onSetPreferred(staged) }
                            dismiss()
                        }
                        .fontWeight(.semibold)
                        .disabled(!changed || isSaving)
                    }
                }
        }
        .presentationDetents([.medium, .large], selection: $detent)
        .sensoryFeedback(.success, trigger: copies)
        .onChange(of: titles) { _, latest in
            guard !touched else { return }
            staged = latest.first(where: \.isPreferred)?.id
        }
    }

    @ViewBuilder
    private var Content: some View {
        if titles.isEmpty {
            EmptyState
        } else {
            ScrollView {
                Explanation

                GlassEffectContainer(spacing: dimensions.spacing.space8) {
                    VStack(spacing: dimensions.spacing.space20) {
                        AutomaticCard

                        LazyVStack(spacing: dimensions.spacing.space8) {
                            ForEach(titles) { title in
                                Row(title)
                            }
                        }
                        .scrollTargetLayout()
                    }
                }
                .padding(.horizontal, dimensions.screenMargin)
                .padding(.bottom, dimensions.spacing.space24)
            }
            .scrollPosition($position)
            .opacity(isSaving ? Layout.savingOpacity : 1)
            .animation(Layout.settle, value: staged)
            .onChange(of: preferred, initial: true) { _, id in
                guard !scrolled, let id else { return }
                scrolled = true
                position.scrollTo(id: id, anchor: .center)
            }
        }
    }

    private var Explanation: some View {
        Text("The one you pick is shown everywhere: your library, search results, and this screen.")
            .font(.footnote)
            .foregroundStyle(.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.bottom, dimensions.spacing.space12)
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

    private func Row(_ title: Title) -> some View {
        let selected = staged == title.id

        return HStack(spacing: dimensions.spacing.space12) {
            Button {
                touched = true
                staged = title.id
            } label: {
                HStack(spacing: dimensions.spacing.space12) {
                    Icon(title)

                    Text(title.value)
                        .font(.subheadline)
                        .foregroundStyle(.textPrimary)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .disabled(isAutomatic)
            .opacity(isAutomatic ? Layout.dimmedOpacity : 1)

            Action("doc.on.doc", label: "Copy title") {
                UIPasteboard.general.string = title.value
                copies += 1
            }

            Action("magnifyingglass", label: "Search every source for this title") {
                onSearch(title.value)
                dismiss()
            }

            Action("wrench.adjustable", label: "Adjust this title's capitalisation") {
                detent = .large
                editing = title
            }
        }
        .padding(dimensions.spacing.space12)
        .glassEffect(
            selected
                ? .regular.tint(Palette.brand.opacity(Layout.tintOpacity))
                : .regular,
            in: .rect(cornerRadius: dimensions.radius.radius16)
        )
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func Action(
        _ symbol: String,
        label: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(width: Layout.iconSize, height: Layout.iconSize)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(label)
    }

    @ViewBuilder
    private func Icon(_ title: Title) -> some View {
        Group {
            if let icon = title.sourceIcon {
                Image(icon)
                    .resizable()
                    .scaledToFit()
            } else {
                RoundedRectangle(cornerRadius: dimensions.radius.radius4)
                    .fill(.primary.opacity(Layout.fillOpacity))
            }
        }
        .frame(width: Layout.iconSize, height: Layout.iconSize)
        .clipShape(.rect(cornerRadius: dimensions.radius.radius4))
    }

    private var EmptyState: some View {
        ContentUnavailableView(
            "No Titles",
            systemImage: "textformat",
            description: Text("This series has no alternative titles stored yet")
        )
    }
}

extension DetailsTitles {
    typealias Title = DetailsComposer.Series.Title
}

// MARK: - Previews

private enum Sample {
    static func title(
        _ id: Int64,
        _ value: String,
        source: String? = "MangaFire",
        icon: ImageResource? = .mangaFire,
        preferred: Bool = false
    ) -> DetailsTitles.Title {
        .init(id: id, value: value, sourceName: source, sourceIcon: icon, isPreferred: preferred)
    }

    static let pool: [DetailsTitles.Title] = [
        title(
            1,
            """
            Tsuihou-kei no Akuyaku Party no Leader ni Tensei Shita node, Zamaa Sareru \
            Mae ni Jibun o Tsuihou Shimashita.
            """, preferred: true),
        title(2, "I Exiled Myself Before the Villains Could", source: "MangaDex", icon: .mangaDex),
        title(3, "Tsuihou-kei no Akuyaku Party", source: "MangaDex", icon: .mangaDex),
        title(4, "追放系の悪役パーティーのリーダーに転生したので", source: nil, icon: nil),
    ]
}

#Preview("Titles") {
    Color.clear.sheet(isPresented: .constant(true)) {
        DetailsTitles(
            titles: Sample.pool,
            isSaving: false,
            onSetPreferred: { _ in },
            onSearch: { _ in },
            onRecase: { _, _ in }
        )
    }
}

#Preview("No preference") {
    Color.clear.sheet(isPresented: .constant(true)) {
        DetailsTitles(
            titles: Sample.pool.map {
                .init(
                    id: $0.id, value: $0.value, sourceName: $0.sourceName,
                    sourceIcon: $0.sourceIcon, isPreferred: false)
            },
            isSaving: false,
            onSetPreferred: { _ in },
            onSearch: { _ in },
            onRecase: { _, _ in }
        )
    }
}

#Preview("Single title") {
    Color.clear.sheet(isPresented: .constant(true)) {
        DetailsTitles(
            titles: [Sample.pool[0]],
            isSaving: false,
            onSetPreferred: { _ in },
            onSearch: { _ in },
            onRecase: { _, _ in }
        )
    }
}

#Preview("Saving") {
    Color.clear.sheet(isPresented: .constant(true)) {
        DetailsTitles(
            titles: Sample.pool,
            isSaving: true,
            onSetPreferred: { _ in },
            onSearch: { _ in },
            onRecase: { _, _ in }
        )
    }
}

#Preview("Empty") {
    Color.clear.sheet(isPresented: .constant(true)) {
        DetailsTitles(
            titles: [],
            isSaving: false,
            onSetPreferred: { _ in },
            onSearch: { _ in },
            onRecase: { _, _ in }
        )
    }
}
