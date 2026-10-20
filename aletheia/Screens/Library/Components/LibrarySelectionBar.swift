//
//  LibrarySelectionBar.swift
//  aletheia
//
//  Created by Angelo Carasig on 15/10/2026.
//

import SwiftUI

enum LibrarySeriesAction: CaseIterable {
    case addToCollection
    case removeFromCollection
    case markRead
    case refresh
    case refreshDetails
    case markUnread
    case removeFromLibrary

    var title: String {
        switch self {
        case .addToCollection: "Add to Collection"
        case .removeFromCollection: "Remove from Collection"
        case .markRead: "Mark as Read"
        case .refresh: "Refresh Chapters"
        case .refreshDetails: "Refresh Details"
        case .markUnread: "Mark as Unread"
        case .removeFromLibrary: "Remove from Library"
        }
    }

    var systemImage: String {
        switch self {
        case .addToCollection: "folder.badge.plus"
        case .removeFromCollection: "folder.badge.minus"
        case .markRead: "checkmark.circle"
        case .refresh: "arrow.clockwise"
        case .refreshDetails: "info.circle"
        case .markUnread: "circle"
        case .removeFromLibrary: "trash"
        }
    }

    var isDestructive: Bool { self == .removeFromLibrary }
}

struct LibrarySelectionBar: View {
    @Environment(\.dimensions) private var dimensions

    let enabled: Bool
    var onAction: (LibrarySeriesAction) -> Void

    private enum Layout {
        static let tint = 0.7
    }

    var body: some View {
        HStack(spacing: dimensions.spacing.space4) {
            Menu {
                Item(.addToCollection)
                Item(.removeFromCollection)
            } label: {
                Icon("folder")
            }
            .accessibilityLabel("Collections")

            Menu {
                Item(.refreshDetails)
                Item(.refresh)
            } label: {
                Icon(LibrarySeriesAction.refresh.systemImage)
            }
            .accessibilityLabel("Refresh")

            Menu {
                Item(.markRead)
                Item(.markUnread)
            } label: {
                Icon("circle.grid.3x3")
            }
            .accessibilityLabel("Read State")

            Icon(LibrarySeriesAction.removeFromLibrary.systemImage, tint: .dangerText)
                .tappable { onAction(.removeFromLibrary) }
                .accessibilityLabel(LibrarySeriesAction.removeFromLibrary.title)
        }
        .menuOrder(.fixed)
        .disabled(!enabled)
        .glassEffect(.regular.tint(Palette.surface.opacity(Layout.tint)).interactive(), in: .capsule)
    }

    private func Item(_ action: LibrarySeriesAction) -> some View {
        Button(
            action.title, systemImage: action.systemImage, role: action.isDestructive ? .destructive : nil
        ) {
            onAction(action)
        }
    }

    private func Icon(_ systemImage: String, tint: Color = .primary) -> some View {
        Image(systemName: systemImage)
            .font(.system(size: dimensions.size.icon20, weight: .medium))
            .frame(width: dimensions.size.controlL, height: dimensions.size.controlL)
            .foregroundStyle(enabled ? AnyShapeStyle(tint) : AnyShapeStyle(.tertiary))
            .contentShape(.circle)
    }
}
