//
//  BackupRestoreScreen.swift
//  aletheia
//
//  Created by Angelo Carasig on 17/8/2026.
//

import SwiftUI

struct BackupRestoreScreen: View {
    @Environment(\.dimensions) private var dimensions

    @State private var showingTrackerRestore = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: dimensions.spacing.space24) {
                VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                    SectionHeader("Import")

                    Card(
                        "Restore from Tracker",
                        systemImage: "tray.and.arrow.down",
                        detail: "Rebuild your library from a tracker's list"
                    ) { showingTrackerRestore = true }
                }

                VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                    SectionHeader("Export")
                }
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.vertical, dimensions.spacing.space16)
        }
        .scrollEdgeEffectStyle(.soft, for: .bottom)
        .navigationTitle("Backup & Restore")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showingTrackerRestore) {
            NavigationStack {
                TrackerRestoreSetupScreen(onFinish: { showingTrackerRestore = false })
            }
        }
    }

    private func Card(
        _ title: String,
        systemImage: String,
        detail: String,
        action: @escaping () -> Void
    ) -> some View {
        HStack(spacing: dimensions.spacing.space12) {
            Image(systemName: systemImage)
                .font(.title3)
                .foregroundStyle(.secondary)
                .frame(width: Layout.glyphWidth)

            VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                Text(title)
                    .font(.subheadline)
                    .fontWeight(.semibold)

                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)

            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(dimensions.spacing.space12)
        .frame(minHeight: dimensions.touchTarget)
        .glassEffect(
            .regular.interactive(),
            in: .rect(cornerRadius: dimensions.radius.radius12, style: .continuous)
        )
        .contentShape(.rect)
        .tappable(action: action)
    }

    private enum Layout {
        static let glyphWidth: CGFloat = 28
    }
}

// MARK: - Previews

#Preview {
    NavigationStack {
        BackupRestoreScreen()
    }
}
