//
//  DisconnectedSourceMigrationScreen.swift
//  aletheia
//
//  Created by Angelo Carasig on 18/8/2026.
//

import SwiftUI

struct DisconnectedSourceMigrationScreen: View {
    var body: some View {
        ContentUnavailableView {
            Label("Coming Soon", systemImage: "cable.connector.slash")
        } description: {
            Text("Moving a series off a disconnected source isn't built yet.")
        }
        .navigationTitle("Disconnected Sources")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Previews

#Preview {
    NavigationStack {
        DisconnectedSourceMigrationScreen()
    }
}
