//
//  CBZExportScreen.swift
//  aletheia
//
//  Created by Angelo Carasig on 18/8/2026.
//

import SwiftUI

struct CBZExportScreen: View {
    var body: some View {
        ContentUnavailableView {
            Label("Coming Soon", systemImage: "doc.zipper")
        } description: {
            Text("CBZ export is coming later.")
        }
        .navigationTitle("Export as CBZ")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Previews

#Preview {
    NavigationStack {
        CBZExportScreen()
    }
}
