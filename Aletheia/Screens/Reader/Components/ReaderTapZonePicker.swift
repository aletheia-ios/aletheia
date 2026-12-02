//
//  ReaderTapZonePicker.swift
//  Aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import SwiftUI

struct ReaderTapZonePicker: View {
    let layout: ReaderTapZones.Layout
    let reversed: Bool
    let isRightToLeft: Bool

    var onSelect: (ReaderTapZones.Layout) -> Void
    var onReverse: (Bool) -> Void

    @Environment(\.dimensions) private var dimensions

    private enum Layout {
        static let mapWidth: CGFloat = 40
        static let mapRatio: CGFloat = 19.5 / 9
        static let rowSpacing: CGFloat = 2
    }

    var body: some View {
        Content
            .readerSheet(Text("Tap Zones"), subtitle: subtitle)
    }
}

// MARK: - Content

extension ReaderTapZonePicker {
    fileprivate var Content: some View {
        ScrollView {
            LazyVStack(spacing: Layout.rowSpacing) {
                FlipRow
                    .padding(.bottom, dimensions.spacing.space12)

                ForEach(ReaderTapZones.Layout.allCases) { option in
                    Row(option)
                }
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.bottom, dimensions.spacing.space24)
        }
        .scrollContentBackground(.hidden)
        .animation(.settle, value: layout)
        .animation(.settle, value: reversed)
    }

    fileprivate func Row(_ option: ReaderTapZones.Layout) -> some View {
        HStack(spacing: dimensions.spacing.space12) {
            ReaderTapZoneMap(layout: option, reversed: reversed, isCompact: true)
                .frame(width: Layout.mapWidth, height: Layout.mapWidth * Layout.mapRatio)
                .clipShape(.rect(cornerRadius: dimensions.radius.radius4))

            VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                Text(option.label)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .lineLimit(1)

                Text(option.summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if option == layout {
                Check
            }
        }
        .padding(dimensions.spacing.space12)
        .background { Highlight(option == layout) }
        .contentShape(.rect)
        .tappable { onSelect(option) }
    }

    fileprivate var FlipRow: some View {
        Toggle(isOn: Binding(get: { reversed }, set: onReverse)) {
            VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                Text("Flip Sides")
                    .font(.subheadline)
                    .fontWeight(.semibold)

                Text(flipSummary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .disabled(!layout.isFlippable)
        .opacity(layout.isFlippable ? 1 : ReaderSheetStyle.inactiveOpacity)
        .padding(dimensions.spacing.space12)
        .background {
            RoundedRectangle(cornerRadius: dimensions.radius.radius16)
                .fill(.primary.opacity(ReaderSheetStyle.tileFill))
        }
    }

    fileprivate var Check: some View {
        Image(systemName: "checkmark")
            .font(.subheadline)
            .fontWeight(.semibold)
            .foregroundStyle(Palette.brand)
    }

    @ViewBuilder
    fileprivate func Highlight(_ shown: Bool) -> some View {
        if shown {
            RoundedRectangle(cornerRadius: dimensions.radius.radius16)
                .fill(Palette.brand.opacity(ReaderSheetStyle.currentFill))
        }
    }
}

// MARK: - Copy

extension ReaderTapZonePicker {
    fileprivate var subtitle: Text {
        Text("Saved across all your series")
    }

    fileprivate var flipSummary: String {
        guard isRightToLeft else { return "Swap the back and forward zones." }
        return "This series reads right to left, so the zones are mirrored already."
    }
}
