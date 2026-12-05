//
//  MigrationsScreen.swift
//  Aletheia
//
//  Created by Angelo Carasig on 18/8/2026.
//

import GRDB
import SwiftUI

struct MigrationsScreen: View {
    @Environment(\.compositor) private var compositor
    @Environment(\.dimensions) private var dimensions

    @State private var showingTrackerRestore = false
    @State private var showingSourceMigration = false
    @State private var showingDisconnectedMigration = false
    @State private var showingBackupImport = false
    @State private var showingBackupExport = false
    @State private var showingRecentBackups = false
    @State private var showingAutoBackup = false
    @State private var pushes = 0

    @State private var showingObsoleteMigration = false
    @State private var hasDisconnectedSources = false
    @State private var hasObsoleteSources = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: dimensions.spacing.space24) {
                VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                    SectionHeader("Back Up")

                    Card(
                        "Create Backup",
                        systemImage: "square.and.arrow.up",
                        detail: "Save your library to a file you can restore later"
                    ) {
                        pushes += 1
                        showingBackupExport = true
                    }

                    Card(
                        "Restore from Backup",
                        systemImage: "shippingbox",
                        detail: "Rebuild your library from a file you saved"
                    ) { showingBackupImport = true }

                    Card(
                        "Recent Backups",
                        systemImage: "clock.arrow.circlepath",
                        detail: "Share or restore a backup you made before"
                    ) {
                        pushes += 1
                        showingRecentBackups = true
                    }

                    Card(
                        "Auto Backup",
                        systemImage: "arrow.triangle.2.circlepath",
                        detail: "Back up your library on a schedule"
                    ) {
                        pushes += 1
                        showingAutoBackup = true
                    }
                }

                VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                    SectionHeader("Bring In")

                    Card(
                        "From a Tracker",
                        systemImage: "tray.and.arrow.down",
                        detail: "Rebuild your library from a tracker's list"
                    ) { showingTrackerRestore = true }
                }

                VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                    SectionHeader("Between Sources")

                    Card(
                        "Move Series",
                        systemImage: "arrow.left.arrow.right",
                        detail: "Move series from one installed source to another"
                    ) { showingSourceMigration = true }

                    Card(
                        "Move Off a Replaced Source",
                        systemImage: "arrow.left.arrow.right.circle",
                        detail: hasObsoleteSources
                            ? "See which sources were replaced"
                            : "No replaced sources right now",
                        enabled: hasObsoleteSources
                    ) { showingObsoleteMigration = true }

                    Card(
                        "Manage Disconnected Sources",
                        systemImage: "cable.connector.slash",
                        detail: hasDisconnectedSources
                            ? "Move series off a source that's no longer installed"
                            : "No disconnected sources right now",
                        enabled: hasDisconnectedSources
                    ) { showingDisconnectedMigration = true }
                }
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.vertical, dimensions.spacing.space16)
        }
        .navigationTitle("Backup & Transfer")
        .navigationSubtitle("Back up, bring in, or move between sources")
        .task { await refreshDisconnectedCheck() }
        .sensoryFeedback(.impact(weight: .light), trigger: pushes)
        .onChange(of: showingDisconnectedMigration) { _, showing in
            guard !showing else { return }
            Task { await refreshDisconnectedCheck() }
        }
        .navigationDestination(isPresented: $showingBackupExport) {
            BackupExportScreen()
        }
        .navigationDestination(isPresented: $showingRecentBackups) {
            RecentBackupsScreen()
        }
        .navigationDestination(isPresented: $showingAutoBackup) {
            AutoBackupScreen()
        }
        .sheet(isPresented: $showingBackupImport) {
            NavigationStack {
                BackupImportScreen(onFinish: { showingBackupImport = false })
            }
            .interactiveDismissDisabled(true)
        }
        .sheet(isPresented: $showingSourceMigration) {
            NavigationStack {
                SourceMigrationScreen(onFinish: { showingSourceMigration = false })
            }
            .interactiveDismissDisabled(true)
        }
        .sheet(isPresented: $showingObsoleteMigration) {
            NavigationStack {
                ObsoleteSourceMigrationScreen(onFinish: { showingObsoleteMigration = false })
            }
        }
        .sheet(isPresented: $showingDisconnectedMigration) {
            NavigationStack {
                DisconnectedSourceMigrationScreen(onFinish: { showingDisconnectedMigration = false }
                )
            }
            .interactiveDismissDisabled(true)
        }
        .sheet(isPresented: $showingTrackerRestore) {
            NavigationStack {
                TrackerRestoreSetupScreen(onFinish: { showingTrackerRestore = false })
            }
            .interactiveDismissDisabled(true)
        }
    }

    private func refreshDisconnectedCheck() async {
        let entries = try? await DisconnectedOriginMigrationSource(database: compositor.database)
            .fetch()
        hasDisconnectedSources = !(entries?.isEmpty ?? true)

        let claims = try? await compositor.database.reader.read { db in
            try SourceClaimRecord.fetchCount(db)
        }
        hasObsoleteSources = (claims ?? 0) > 0

        #if DEBUG
            if DemoMode.holds("settings-transfer-open") {
                hasDisconnectedSources = true
                hasObsoleteSources = true
            }
        #endif
    }

    private func Card(
        _ title: String,
        systemImage: String,
        detail: String,
        enabled: Bool = true,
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
                    .contentTransition(.opacity)
            }

            Spacer(minLength: 0)

            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(dimensions.spacing.space12)
        .frame(minHeight: dimensions.touchTarget)
        .background(
            Palette.surface,
            in: .rect(cornerRadius: dimensions.radius.radius12, style: .continuous)
        )
        .contentShape(.rect)
        .opacity(enabled ? 1 : 0.5)
        .tappable(action: action)
        .disabled(!enabled)
        .animation(.settle, value: enabled)
    }

    private enum Layout {
        static let glyphWidth: CGFloat = 28
    }
}
