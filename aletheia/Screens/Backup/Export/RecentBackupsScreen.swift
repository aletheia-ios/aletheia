//
//  RecentBackupsScreen.swift
//  aletheia
//
//  Created by Angelo Carasig on 18/8/2026.
//

import SwiftUI

struct RecentBackupsScreen: View {
    var body: some View {
        ContentUnavailableView {
            Label("No Backups Yet", systemImage: "clock.arrow.circlepath")
        } description: {
            Text(
                "Exported and auto backups show up here."
            )
        }
        .navigationTitle("Recent Backups")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Previews

#Preview {
    NavigationStack {
        RecentBackupsScreen()
    }
}
