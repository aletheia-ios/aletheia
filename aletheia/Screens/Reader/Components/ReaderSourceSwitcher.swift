//
//  ReaderSourceSwitcher.swift
//  aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import SwiftUI
import Tagged

struct ReaderSourceSwitcher: View {
    let slot: ChapterSlot?
    let active: ChapterRecord.ID?
    let isLoading: Bool
    var onSelect: (ChapterSlot.Option) -> Void

    @Environment(\.dimensions) private var dimensions
    @Environment(\.dismiss) private var dismiss

    private enum Layout {
        static let iconSize: CGFloat = 24
        static let markerSize: CGFloat = 8
        static let titleInset: CGFloat = 20
        static let untitled = "No title provided"
        static let fillOpacity: Double = 0.1
        static let rowSpacing: CGFloat = 8
        static let sectionGap: CGFloat = 20
        static let tintOpacity: Double = 0.3
        static let skeletonRows = 6
    }

    fileprivate struct Source: Identifiable {
        let id: OriginRecord.ID
        let name: String
        let slug: String
        let icon: URL?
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
                        slug: option.seriesSlug,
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
        if let slot, !slot.options.isEmpty {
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
                "No Sources",
                systemImage: "square.stack.3d.up.slash",
                description: Text(
                    "No installed source has this chapter. Add another source to the series to read it from elsewhere."
                )
            )
            .transition(.opacity)
        }
    }

    fileprivate func Options(_ slot: ChapterSlot) -> some View {
        let grouped = sources(of: slot)
        let names = grouped.map(\.name)

        return ScrollView {
            GlassEffectContainer(spacing: dimensions.spacing.space4) {
                LazyVStack(alignment: .leading, spacing: Layout.sectionGap) {
                    ForEach(grouped) { source in
                        VStack(alignment: .leading, spacing: Layout.rowSpacing) {
                            SourceHeader(
                                source,
                                marker: OriginMarker.make(
                                    slug: source.slug, name: source.name, among: names))

                            ForEach(source.options) { option in
                                OptionRow(option, slot: slot)
                            }
                        }
                    }

                    if slot.options.count == 1 {
                        Alone
                    }
                }
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.top, dimensions.spacing.space8)
            .padding(.bottom, dimensions.spacing.space24)
        }
        .scrollContentBackground(.hidden)
        .animation(.settle, value: active)
    }

    fileprivate func SourceHeader(_ source: Source, marker: String?) -> some View {
        HStack(spacing: dimensions.spacing.space8) {
            Icon(source.icon)

            Text(source.name)
                .font(.footnote)
                .fontWeight(.semibold)
                .foregroundStyle(.secondary)
                .lineLimit(1)

            if let marker {
                Text(marker)
                    .font(.footnote)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, dimensions.spacing.space12)
        .padding(.bottom, dimensions.spacing.space4)
        .accessibilityAddTraits(.isHeader)
    }

    fileprivate func OptionRow(_ option: ChapterSlot.Option, slot: ChapterSlot) -> some View {
        let current = option.id == active

        return VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
            HStack(spacing: dimensions.spacing.space12) {
                Marker(current)

                Text(headline(option))
                    .font(.subheadline)
                    .fontWeight(current ? .semibold : .regular)
                    .lineLimit(1)

                Spacer(minLength: dimensions.spacing.space8)

                HStack(spacing: dimensions.spacing.space4) {
                    Stored(option.downloaded)

                    Text(detail(option, current: current))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .layoutPriority(1)
            }

            Text(distinctTitle(option, slot: slot) ?? Layout.untitled)
                .font(.caption)
                .foregroundStyle(.tertiary)
                .lineLimit(1)
                .padding(.leading, Layout.titleInset)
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
    fileprivate func Marker(_ shown: Bool) -> some View {
        Circle()
            .fill(shown ? Palette.brand : .clear)
            .frame(width: Layout.markerSize, height: Layout.markerSize)
    }

    @ViewBuilder
    fileprivate func Stored(_ shown: Bool) -> some View {
        if shown {
            Image(systemName: "arrow.down.circle.fill")
                .font(.caption)
                .foregroundStyle(Palette.successText)
                .accessibilityLabel("Downloaded")
        }
    }

    @ViewBuilder
    fileprivate func Icon(_ icon: URL?) -> some View {
        if let icon {
            SourceIcon(icon, size: Layout.iconSize)
        } else {
            RoundedRectangle(cornerRadius: dimensions.radius.radius4)
                .fill(.primary.opacity(Layout.fillOpacity))
                .frame(width: Layout.iconSize, height: Layout.iconSize)
        }
    }

    fileprivate var Alone: some View {
        Text(
            "No other source has this chapter. Add another source to the series to read it from elsewhere."
        )
        .font(.caption)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, dimensions.spacing.space12)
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

    fileprivate func headline(_ option: ChapterSlot.Option) -> String {
        let scanlator = option.scanlator.isEmpty ? "Unknown scanlator" : option.scanlator
        let flag = option.language.flag
        return flag.isEmpty ? scanlator : "\(scanlator)  \(flag)"
    }

    fileprivate func detail(_ option: ChapterSlot.Option, current: Bool) -> String {
        let published = option.publishedDate.relative()
        guard let published else { return current ? "Reading now" : "" }
        return current ? "Reading now · \(published)" : published
    }

    fileprivate func distinctTitle(_ option: ChapterSlot.Option, slot: ChapterSlot) -> String? {
        let title = option.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }

        let plain = number(slot.number)
        let restatements = [plain, "Chapter \(plain)", "Ch. \(plain)", "Ch \(plain)"]
        guard !restatements.contains(where: { $0.caseInsensitiveCompare(title) == .orderedSame })
        else { return nil }

        return title
    }
}
