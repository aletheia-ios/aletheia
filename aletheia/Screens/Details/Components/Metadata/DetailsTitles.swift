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
    let canRefresh: Bool
    var onSetPreferred: (Int64?) -> Void
    var onSearch: (String) -> Void
    var onRecase: (Int64, String) -> Void
    var onRefresh: () -> Void

    @Environment(\.dimensions) private var dimensions
    @Environment(\.dismiss) private var dismiss

    @State private var staged: Int64?
    @State private var touched = false
    @State private var copies = 0
    @State private var editing: Title?
    @State private var detent: PresentationDetent = .medium
    @State private var scrolled = false
    @State private var position = ScrollPosition(idType: Int64.self)

    init(
        titles: [Title],
        isSaving: Bool,
        canRefresh: Bool,
        onSetPreferred: @escaping (Int64?) -> Void,
        onSearch: @escaping (String) -> Void,
        onRecase: @escaping (Int64, String) -> Void,
        onRefresh: @escaping () -> Void
    ) {
        self.titles = titles
        self.isSaving = isSaving
        self.canRefresh = canRefresh
        self.onSetPreferred = onSetPreferred
        self.onSearch = onSearch
        self.onRecase = onRecase
        self.onRefresh = onRefresh

        _staged = State(initialValue: titles.first(where: \.isPreferred)?.id)
    }

    private enum Layout {
        static let iconSize: CGFloat = 22
        static let tintOpacity: Double = 0.3
        static let savingOpacity: Double = 0.6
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
        .sensoryFeedback(.selection, trigger: staged)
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
                GlassEffectContainer(spacing: dimensions.spacing.space8) {
                    VStack(spacing: dimensions.spacing.space20) {
                        AutomaticRow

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

    private var AutomaticRow: some View {
        Choice(selected: staged == nil, select: nil) {
            Image(systemName: "wand.and.stars")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(width: Layout.iconSize, height: Layout.iconSize)
        } label: {
            Name("Automatic", caption: "Follows your source priority")
        } trailing: {
            MoreButton.hidden()
        }
    }

    private func Row(_ title: Title) -> some View {
        Choice(selected: staged == title.id, select: title.id) {
            SourceIcon(title.sourceIcon, size: Layout.iconSize)
        } label: {
            Name(title.value, caption: title.sourceName)
        } trailing: {
            Menu {
                Actions(title)
            } label: {
                MoreButton
            }
            .accessibilityLabel("More for \(title.value)")
        }
        .contextMenu { Actions(title) }
    }

    private func Name(_ text: String, caption: String?) -> some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.textPrimary)
                .multilineTextAlignment(.leading)

            if let caption {
                Text(caption)
                    .font(.caption)
                    .foregroundStyle(.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func Choice<Icon: View, Content: View, Trailing: View>(
        selected: Bool,
        select id: Int64?,
        @ViewBuilder icon: () -> Icon,
        @ViewBuilder label: () -> Content,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        HStack(spacing: dimensions.spacing.space4) {
            Button {
                touched = true
                staged = id
            } label: {
                HStack(spacing: dimensions.spacing.space12) {
                    icon()

                    label()

                    Image(systemName: "checkmark")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.brand)
                        .opacity(selected ? 1 : 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)

            trailing()
        }
        .padding(.leading, dimensions.spacing.space12)
        .padding(.vertical, dimensions.spacing.space8)
        .glassEffect(
            selected
                ? .regular.tint(Palette.brand.opacity(Layout.tintOpacity))
                : .regular,
            in: .rect(cornerRadius: dimensions.radius.radius16)
        )
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var MoreButton: some View {
        Image(systemName: "ellipsis")
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .frame(width: dimensions.touchTarget, height: dimensions.touchTarget)
            .contentShape(.rect)
    }

    @ViewBuilder
    private func Actions(_ title: Title) -> some View {
        Button("Copy", systemImage: "doc.on.doc") {
            UIPasteboard.general.string = title.value
            copies += 1
        }

        Button("Search Every Source", systemImage: "magnifyingglass") {
            onSearch(title.value)
            dismiss()
        }

        Button("Adjust Capitalisation", systemImage: "textformat") {
            detent = .large
            editing = title
        }
    }

    private var EmptyState: some View {
        ContentUnavailableView {
            Label("No Titles", systemImage: "textformat")
        } description: {
            Text("This series has no alternative titles stored yet.")
        } actions: {
            Button("Refresh Details", action: onRefresh)
                .disabled(!canRefresh)
        }
    }
}

extension DetailsTitles {
    typealias Title = DetailsComposer.Series.Title
}
