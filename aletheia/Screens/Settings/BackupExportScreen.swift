//
//  BackupExportScreen.swift
//  aletheia
//
//  Created by Angelo Carasig on 18/8/2026.
//

import SwiftUI

struct BackupExportScreen: View {
    var body: some View {
        ContentUnavailableView {
            Label("Coming Soon", systemImage: "shippingbox")
        } description: {
            Text("Backup export is still to do.")
        }
        .navigationTitle("Backup Your Library")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Previews

#Preview {
    NavigationStack {
        BackupExportScreen()
    }
}
