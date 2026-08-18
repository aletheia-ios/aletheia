//
//  AletheiaBackupImportScreen.swift
//  aletheia
//
//  Created by Angelo Carasig on 18/8/2026.
//

import SwiftUI

struct AletheiaBackupImportScreen: View {
    var body: some View {
        ContentUnavailableView {
            Label("Coming Soon", systemImage: "shippingbox")
        } description: {
            Text("Backup restore isn't done yet.")
        }
        .navigationTitle("From an Aletheia Backup")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Previews

#Preview {
    NavigationStack {
        AletheiaBackupImportScreen()
    }
}
