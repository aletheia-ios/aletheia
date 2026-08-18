//
//  OtherReaderImportScreen.swift
//  aletheia
//
//  Created by Angelo Carasig on 18/8/2026.
//

import SwiftUI

struct OtherReaderImportScreen: View {
    var body: some View {
        ContentUnavailableView {
            Label("Coming Soon", systemImage: "square.and.arrow.down")
        } description: {
            Text(
                "Tachiyomi/Mihon import isn't done yet."
            )
        }
        .navigationTitle("From Another Reader")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Previews

#Preview {
    NavigationStack {
        OtherReaderImportScreen()
    }
}
