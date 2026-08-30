//
//  ReaderChapterList.swift
//  aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import SwiftUI

struct ReaderChapterList: View {
    let seriesTitle: String
    let slots: [ChapterSlot]
    let current: Double?
    let isLoading: Bool
    var onSelect: (ChapterSlot) -> Void

    @Environment(\.dimensions) private var dimensions
    @Environment(\.dismiss) private var dismiss

    @State private var anchored = false
    @State private var currentIsVisible = true
    @State private var currentIsAbove = true

    private enum Layout {
        static let iconSize: CGFloat = 32
        static let progressHeight: CGFloat = 3
        static let finishedOpacity: Double = 0.4
        static let fillOpacity: Double = 0.1
        static let currentOpacity: Double = 0.15
        static let skeletonRows = 10
        static let skeletonBarHeight: CGFloat = 10
        static let skeletonTitle: CGFloat = 150
        static let skeletonMeta: CGFloat = 90
        static let jump: Animation = .snappy(duration: 0.3)
    }

    private var ordered: [ChapterSlot] {
        slots.reversed()
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                Content(proxy)
                    .overlay(alignment: .bottom) { JumpToCurrent(proxy) }
            }
            .navigationTitle(seriesTitle)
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
        .animation(.settle, value: phase)
    }
}

// MARK: - Chrome

extension ReaderChapterList {
    fileprivate var subtitle: Text {
        guard !slots.isEmpty else { return Text("") }
        guard let current else { return Text("^[\(slots.count) chapter](inflect: true)") }

        return Text("^[\(slots.count) chapter](inflect: true) · on \(number(current))")
    }

    @ViewBuilder
    fileprivate func JumpToCurrent(_ proxy: ScrollViewProxy) -> some View {
        if let current, !currentIsVisible, !slots.isEmpty {
            Button {
                withAnimation(Layout.jump) {
                    proxy.scrollTo(current, anchor: .center)
                }
            } label: {
                Label(
                    "Back to Chapter \(number(current))",
                    systemImage: currentIsAbove ? "chevron.up" : "chevron.down"
                )
                .font(.subheadline)
                .fontWeight(.semibold)
                .padding(.horizontal, dimensions.spacing.space8)
                .padding(.vertical, dimensions.spacing.space4)
            }
            .buttonStyle(.glassProminent)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .tint(.brand)
            .padding(.bottom, dimensions.spacing.space16)
            .transition(.move(edge: currentIsAbove ? .top : .bottom).combined(with: .opacity))
        }
    }
}

// MARK: - Content

extension ReaderChapterList {
    fileprivate var phase: LoadPhase {
        if !slots.isEmpty { .content } else if isLoading { .pending } else { .empty }
    }

    @ViewBuilder
    fileprivate func Content(_ proxy: ScrollViewProxy) -> some View {
        switch phase {
        case .pending:
            Skeleton
                .transition(.opacity)
        case .empty, .failed:
            ContentUnavailableView(
                "No Chapters",
                systemImage: "book.closed",
                description: Text("Nothing readable was found for this series.")
            )
            .transition(.opacity)
        case .content:
            Rows(proxy)
                .transition(.opacity)
        }
    }

    fileprivate func Rows(_ proxy: ScrollViewProxy) -> some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(ordered) { slot in
                    Divider()
                        .padding(.horizontal, dimensions.screenMargin)
                    Row(slot)
                        .id(slot.number)
                }
            }
            .scrollTargetLayout()
            .padding(.bottom, dimensions.spacing.space64)
        }
        .scrollContentBackground(.hidden)
        .onChange(of: slots.isEmpty, initial: true) {
            guard !anchored, !slots.isEmpty, let current else { return }
            anchored = true
            proxy.scrollTo(current, anchor: .center)
        }
        .onScrollTargetVisibilityChange(idType: Double.self) { visible in
            guard let current else { return }
            let above = visible.max().map { current > $0 } ?? currentIsAbove
            withAnimation(Layout.jump) {
                currentIsVisible = visible.contains(current)
                currentIsAbove = above
            }
        }
    }

    fileprivate func Row(_ slot: ChapterSlot) -> some View {
        HStack(spacing: dimensions.spacing.space12) {
            SourceIcon(slot)

            VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                Text(title(slot))
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .lineLimit(1)

                Text(meta(slot))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                if slot.started {
                    ProgressView(value: slot.progress)
                        .tint(.brand)
                        .frame(height: Layout.progressHeight)
                        .clipShape(.capsule)
                        .padding(.top, dimensions.spacing.space4)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if slot.finished {
                Image(systemName: "checkmark")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, dimensions.screenMargin)
        .padding(.vertical, dimensions.spacing.space12)
        .background {
            if isCurrent(slot) {
                RoundedRectangle(cornerRadius: dimensions.radius.radius12, style: .continuous)
                    .fill(Palette.brand.opacity(Layout.currentOpacity))
                    .padding(.horizontal, dimensions.spacing.space8)
                    .padding(.vertical, dimensions.spacing.space4)
            }
        }
        .opacity(slot.finished && !isCurrent(slot) ? Layout.finishedOpacity : 1)
        .contentShape(.rect)
        .tappable {
            onSelect(slot)
            dismiss()
        }
    }

    @ViewBuilder
    fileprivate func SourceIcon(_ slot: ChapterSlot) -> some View {
        if let icon = slot.best.sourceIcon {
            Image(icon)
                .resizable()
                .scaledToFit()
                .frame(width: Layout.iconSize, height: Layout.iconSize)
                .clipShape(.rect(cornerRadius: dimensions.radius.radius8))
        } else {
            RoundedRectangle(cornerRadius: dimensions.radius.radius8)
                .fill(.primary.opacity(Layout.fillOpacity))
                .frame(width: Layout.iconSize, height: Layout.iconSize)
        }
    }
}

// MARK: - Copy

extension ReaderChapterList {
    fileprivate func isCurrent(_ slot: ChapterSlot) -> Bool {
        slot.number == current
    }

    fileprivate func title(_ slot: ChapterSlot) -> String {
        let label = "Chapter \(number(slot.number))"
        let title = slot.best.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, title.lowercased() != label.lowercased() else { return label }
        return "\(label) · \(title)"
    }

    fileprivate func meta(_ slot: ChapterSlot) -> String {
        [
            slot.best.scanlator,
            slot.best.language.flag,
            slot.best.publishedDate.formatted(.relative(presentation: .numeric)),
        ]
        .filter { !$0.isEmpty }
        .joined(separator: " • ")
    }

    fileprivate func number(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...2)))
    }
}

// MARK: - Loading

extension ReaderChapterList {
    fileprivate var Skeleton: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(0..<Layout.skeletonRows, id: \.self) { _ in
                    Divider()
                    SkeletonRow
                }
            }
            .padding(.horizontal, dimensions.screenMargin)
            .shimmer()
        }
        .scrollContentBackground(.hidden)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    fileprivate var SkeletonRow: some View {
        HStack(spacing: dimensions.spacing.space12) {
            RoundedRectangle(cornerRadius: dimensions.radius.radius8)
                .fill(.primary.opacity(Layout.fillOpacity))
                .frame(width: Layout.iconSize, height: Layout.iconSize)

            VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
                Bar(Layout.skeletonTitle)
                Bar(Layout.skeletonMeta)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, dimensions.spacing.space12)
    }

    fileprivate func Bar(_ width: CGFloat) -> some View {
        Capsule()
            .fill(.primary.opacity(Layout.fillOpacity))
            .frame(maxWidth: width, alignment: .leading)
            .frame(height: Layout.skeletonBarHeight)
    }
}
