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
        .disabled(!inLibrary)

        Divider()

        Button(role: .destructive, action: onResetSeries) {
            Label("Reset Series", systemImage: "arrow.counterclockwise")
        }
        .disabled(!inLibrary)
    }
}
