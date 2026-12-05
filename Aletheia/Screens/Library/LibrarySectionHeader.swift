//
//  LibrarySectionHeader.swift
//  Aletheia
//
//  Created by Angelo Carasig on 17/9/2026.
//

import SwiftUI

struct LibrarySectionHeader: View {
    static let pillHeight: CGFloat = 32

    let section: LibraryViewModel.Section
    let folded: Bool
    var onFold: () -> Void
    var onSort: () -> Void
    var onRefresh: () -> Void
    var onRandom: () -> Void
    var onCollapseOthers: () -> Void
    var onMarkAllRead: () -> Void
    var onEdit: () -> Void
    var onDelete: () -> Void

    @Environment(\.dimensions) private var dimensions

    private enum Layout {
        static let foldedRotation: Double = -90
    }

    var body: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
            HStack(spacing: dimensions.spacing.space8) {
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
                            .frame(width: Self.pillHeight, height: Self.pillHeight)
                            .background(.surface, in: .circle)
                            .contentShape(.circle)
                            .tappable(action: onRefresh)
                            .accessibilityLabel("Refresh \(section.name)")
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
        .padding(.bottom, dimensions.spacing.space12)
        .contentShape(.rect)
        .contextMenu {
            Section {
                Button("Open Random", systemImage: "dice", action: onRandom)
                    .disabled(section.isLocked || section.entries.isEmpty)
                Button(
                    "Collapse Others", systemImage: "rectangle.compress.vertical",
                    action: onCollapseOthers)
            }

            Section {
                Button("Mark All as Read", systemImage: "checkmark.circle", action: onMarkAllRead)
                    .disabled(
                        section.isLocked || section.entries.allSatisfy { $0.unreadCount == 0 })
            }

            Section {
                Button("Edit", systemImage: "pencil", action: onEdit)
                    .disabled(section.collectionId == nil || section.isLocked)
                Button("Delete", systemImage: "trash", role: .destructive, action: onDelete)
                    .disabled(section.collectionId == nil)
            }
        }
    }

    private var FoldControl: some View {
        HStack(spacing: dimensions.spacing.space8) {
            Image(systemName: "chevron.down")
                .font(.caption)
                .fontWeight(.semibold)
                .foregroundStyle(.secondary)
                .rotationEffect(.degrees(folded ? Layout.foldedRotation : 0))
                .animation(.settle, value: folded)

            if section.isLocked {
                BrailleText(text: section.name)
                    .font(.title3)
                    .fontWeight(.bold)
            } else {
                Text(section.name)
                    .font(.title3)
                    .fontWeight(.bold)
                    .lineLimit(1)
            }

            Text("\(section.entries.count)")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .layoutPriority(1)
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
        .padding(.horizontal, dimensions.spacing.space12)
        .fixedSize()
        .frame(height: Self.pillHeight)
        .background(.surface, in: .capsule)
        .contentShape(.capsule)
        .tappable(action: onSort)
        .animation(.settle, value: section.sort)
        .animation(.settle, value: section.ascending)
        .accessibilityLabel("Sort \(section.name)")
        .accessibilityValue(
            "\(section.sort.label), \(section.sort.direction(ascending: section.ascending))")
    }
}
