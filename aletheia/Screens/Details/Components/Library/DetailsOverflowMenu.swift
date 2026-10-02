//
//  DetailsOverflowMenu.swift
//  aletheia
//
//  Created by Angelo Carasig on 30/8/2026.
//

import SwiftUI

struct DetailsOverflowMenu: View {
    let inLibrary: Bool
    let canRefresh: Bool
    let canRefreshMetadata: Bool
    var onRefreshChapters: () -> Void
    var onRefreshMetadata: () -> Void
    var onEditDetails: () -> Void
    var onMerge: () -> Void
    var onResetSeries: () -> Void
    var onDownloadAll: () -> Void
    var onDownloadUnread: () -> Void
    var onDeleteRead: () -> Void
    var onDeleteDownloads: () -> Void
    var onMarkAll: (_ read: Bool) -> Void

    var body: some View {
        Button(action: onEditDetails) {
            Label("Edit Details", systemImage: "pencil")
        }

        Button(action: onRefreshMetadata) {
            Label("Refresh Details", systemImage: "arrow.triangle.2.circlepath")
        }
        .disabled(!canRefreshMetadata)

        Button(action: onRefreshChapters) {
            Label("Refresh Chapters", systemImage: "arrow.clockwise")
        }
        .disabled(!canRefresh)

        Button(action: onMerge) {
            Label("Merge Into", systemImage: "arrow.triangle.merge")
        }

        Menu {
            Button(action: onDownloadAll) {
                Label("Download All", systemImage: "arrow.down.circle.fill")
            }
            .disabled(!canRefresh)

            Button(action: onDownloadUnread) {
                Label("Download Unread", systemImage: "arrow.down.circle")
            }
            .disabled(!canRefresh)

            Button(role: .destructive, action: onDeleteRead) {
                Label("Delete Read", systemImage: "checkmark.circle.badge.xmark")
            }

            Button(role: .destructive, action: onDeleteDownloads) {
                Label("Delete All", systemImage: "trash")
            }
        } label: {
            Label("Downloads", systemImage: "arrow.down.circle")
        }

        Menu {
            Button { onMarkAll(true) } label: {
                Label("Mark All as Read", systemImage: "checkmark.circle.fill")
            }

            Button { onMarkAll(false) } label: {
                Label("Mark All as Unread", systemImage: "x.circle.fill")
            }
        } label: {
            Label("Progress", systemImage: "checkmark.circle")
        }

        Divider()

        Button(role: .destructive, action: onResetSeries) {
            Label("Reset Series", systemImage: "arrow.counterclockwise")
        }
        .disabled(!inLibrary)
    }
}
