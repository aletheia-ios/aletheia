//
//  LibrarySectionHeader.swift
//  aletheia
//
//  Created by Angelo Carasig on 17/9/2026.
//

import SwiftUI

struct LibrarySectionHeader: View {
    let section: LibraryViewModel.Section
    let folded: Bool
    var onFold: () -> Void
    var onSort: () -> Void
    var onRefresh: () -> Void

    @Environment(\.dimensions) private var dimensions

    private enum Layout {
        static let foldedRotation: Double = -90
    }

    var body: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
            HStack(spacing: dimensions.spacing.space12) {
                FoldControl

                Spacer()

                if section.isLocked {
                    Image(systemName: "lock.fill")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    SortControl

                    if !section.entries.isEmpty {
                        Image(systemName: "arrow.clockwise")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .tappable(action: onRefresh)
                    }
                }
            }

            if let summary = section.summary, !section.isLocked {
                Text(summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .padding(.top, dimensions.spacing.space12)
        .padding(.bottom, dimensions.spacing.space8)
    }

    private var FoldControl: some View {
        HStack(spacing: dimensions.spacing.space12) {
            Image(systemName: "chevron.down")
                .font(.caption)
                .fontWeight(.semibold)
                .foregroundStyle(.secondary)
                .rotationEffect(.degrees(folded ? Layout.foldedRotation : 0))
                .animation(.settle, value: folded)

            if section.isLocked {
                BrailleText(text: section.name)
                    .font(.headline)
            } else {
                Text(section.name)
                    .font(.headline)
            }

            Text("\(section.entries.count)")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .contentShape(.rect)
        .tappable(action: onFold)
        .accessibilityAddTraits(.isHeader)
        .accessibilityValue(folded ? "Collapsed" : "Expanded")
    }

    private var SortControl: some View {
        HStack(spacing: dimensions.spacing.space4) {
            Image(systemName: section.ascending ? "arrow.up" : "arrow.down")
                .font(.caption)
                .fontWeight(.semibold)
                .contentTransition(.symbolEffect(.replace))

            Text(section.sort.label)
                .font(.subheadline)
                .lineLimit(1)
                .contentTransition(.opacity)
        }
        .foregroundStyle(.secondary)
        .contentShape(.rect)
        .tappable(action: onSort)
        .animation(.settle, value: section.sort)
        .animation(.settle, value: section.ascending)
        .accessibilityLabel("Sort \(section.name)")
        .accessibilityValue("\(section.sort.label), \(section.sort.direction(ascending: section.ascending))")
    }
}
