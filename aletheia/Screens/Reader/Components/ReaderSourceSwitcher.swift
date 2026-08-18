//
//  ReaderSourceSwitcher.swift
//  aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import SwiftUI

struct ReaderSourceSwitcher: View {
    let slot: ChapterSlot?
    let active: ChapterRecord.ID?
    let isLoading: Bool
    var onSelect: (ChapterSlot.Option) -> Void

    @Environment(\.dimensions) private var dimensions
    @Environment(\.dismiss) private var dismiss

    @State private var expanded: Set<OriginRecord.ID> = []

    private enum Layout {
        static let iconSize: CGFloat = 32
        static let fillOpacity: Double = 0.1
        static let currentOpacity: Double = 0.15
        static let rowSpacing: CGFloat = 2
        static let indent: CGFloat = 44
        static let expand: Animation = .snappy(duration: 0.25)
        static let skeletonRows = 6
    }

    private struct Source: Identifiable {
        let id: OriginRecord.ID
        let name: String
        let icon: ImageResource?
        var options: [ChapterSlot.Option]
    }

    private func sources(of slot: ChapterSlot) -> [Source] {
        var result: [Source] = []
        for option in slot.options {
            if let index = result.firstIndex(where: { $0.id == option.originId }) {
                result[index].options.append(option)
            } else {
                result.append(
                    Source(
                        id: option.originId,
                        name: option.sourceName ?? "Unavailable Source",
                        icon: option.sourceIcon,
                        options: [option]
                    )
                )
            }
        }
        return result
    }

    var body: some View {
        NavigationStack {
            Content
                .navigationTitle("Read From")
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

// MARK: - Content

extension ReaderSourceSwitcher {
    fileprivate var phase: LoadPhase {
        if let slot, slot.options.count > 1 {
            .content
        } else if isLoading {
            .pending
        } else {
            .empty
        }
    }

    @ViewBuilder
    fileprivate var Content: some View {
        switch phase {
        case .content:
            if let slot {
                Options(slot)
                    .transition(.opacity)
            }
        case .pending:
            SheetSkeleton(rows: Layout.skeletonRows)
                .transition(.opacity)
        case .empty, .failed:
            ContentUnavailableView(
                "Only One Source",
                systemImage: "square.stack.3d.up.slash",
                description: Text(
                    "No other source has this chapter. Add another source to the series to read it from elsewhere."
                )
            )
            .transition(.opacity)
        }
    }

    fileprivate func Options(_ slot: ChapterSlot) -> some View {
        ScrollView {
            LazyVStack(spacing: Layout.rowSpacing) {
                ForEach(sources(of: slot)) { source in
                    SourceRow(source)

                    if source.options.count > 1, expanded.contains(source.id) {
                        ForEach(source.options) { option in
                            ScanlatorRow(option)
                        }
                    }
                }
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.bottom, dimensions.spacing.space24)
        }
        .scrollContentBackground(.hidden)
        .animation(Layout.expand, value: expanded)
        .animation(.settle, value: active)
        .onAppear {
            guard let source = sources(of: slot).first(where: { holds($0) }) else { return }
            expanded.insert(source.id)
        }
    }

    private func SourceRow(_ source: Source) -> some View {
        let many = source.options.count > 1

        return HStack(spacing: dimensions.spacing.space12) {
            SourceIcon(source.icon)

            VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                Text(source.name)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .lineLimit(1)

                Group {
                    if many {
                        Text("^[\(source.options.count) scanlator](inflect: true)")
                    } else {
                        Text(meta(source.options[0]))
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if many {
                Image(systemName: "chevron.down")
                    .font(.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(expanded.contains(source.id) ? 0 : -90))
            }
        }
        .padding(dimensions.spacing.space12)
        .background { Highlight(holds(source) && !expanded.contains(source.id)) }
        .contentShape(.rect)
        .tappable {
            guard many else {
                onSelect(source.options[0])
                dismiss()
                return
            }
            if expanded.contains(source.id) {
                expanded.remove(source.id)
            } else {
                expanded.insert(source.id)
            }
        }
    }

    fileprivate func ScanlatorRow(_ option: ChapterSlot.Option) -> some View {
        HStack(spacing: dimensions.spacing.space12) {
            Text(meta(option))
                .font(.subheadline)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)

            Stored(option.downloaded)
        }
        .padding(dimensions.spacing.space12)
        .padding(.leading, Layout.indent)
        .background { Highlight(option.id == active) }
        .contentShape(.rect)
        .accessibilityAddTraits(option.id == active ? .isSelected : [])
        .tappable {
            onSelect(option)
            dismiss()
        }
        .transition(.opacity.combined(with: .move(edge: .top)))
    }

    @ViewBuilder
    fileprivate func Stored(_ shown: Bool) -> some View {
        if shown {
            Image(systemName: "arrow.down.circle.fill")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .accessibilityLabel("Downloaded")
        }
    }

    @ViewBuilder
    fileprivate func Highlight(_ shown: Bool) -> some View {
        if shown {
            RoundedRectangle(cornerRadius: dimensions.radius.radius16)
                .fill(Palette.brand.opacity(Layout.currentOpacity))
        }
    }

    @ViewBuilder
    fileprivate func SourceIcon(_ icon: ImageResource?) -> some View {
        if let icon {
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

    private func holds(_ source: Source) -> Bool {
        source.options.contains { $0.id == active }
    }
}

// MARK: - Copy

extension ReaderSourceSwitcher {
    fileprivate var subtitle: Text {
        guard let slot else { return Text("") }

        let count = Set(slot.options.map(\.originId)).count
        guard count > 1 else { return Text("Chapter \(number(slot.number))") }

        return Text("Chapter \(number(slot.number)) · ^[\(count) source](inflect: true)")
    }

    fileprivate func number(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...2)))
    }

    fileprivate func meta(_ option: ChapterSlot.Option) -> String {
        [option.scanlator, option.language.flag]
            .filter { !$0.isEmpty }
            .joined(separator: " • ")
    }
}
