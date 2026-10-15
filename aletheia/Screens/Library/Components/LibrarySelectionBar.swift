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

    var body: some View {
        HStack(spacing: dimensions.spacing.space4) {
            Menu {
                Item(.addToCollection)
                Item(.removeFromCollection)
            } label: {
                Icon("folder")
            }
            .accessibilityLabel("Collections")

            Icon(LibrarySeriesAction.markRead.systemImage)
                .tappable { onAction(.markRead) }
                .accessibilityLabel(LibrarySeriesAction.markRead.title)

            Icon(LibrarySeriesAction.refresh.systemImage)
                .tappable { onAction(.refresh) }
                .accessibilityLabel(LibrarySeriesAction.refresh.title)

            Menu {
                Item(.refreshDetails)
                Item(.markUnread)
                Divider()
                Item(.removeFromLibrary)
            } label: {
                Icon("ellipsis")
            }
            .accessibilityLabel("More")
        }
        .disabled(!enabled)
        .glassEffect(.regular.interactive(), in: .capsule)
    }

    private func Item(_ action: LibrarySeriesAction) -> some View {
        Button(
            action.title, systemImage: action.systemImage, role: action.isDestructive ? .destructive : nil
        ) {
            onAction(action)
        }
    }

    private func Icon(_ systemImage: String) -> some View {
        Image(systemName: systemImage)
            .font(.system(size: dimensions.size.icon20, weight: .medium))
            .frame(width: dimensions.size.controlL, height: dimensions.size.controlL)
            .foregroundStyle(enabled ? AnyShapeStyle(.primary) : AnyShapeStyle(.tertiary))
            .contentShape(.circle)
    }
}
