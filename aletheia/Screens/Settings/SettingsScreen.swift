//
//  SettingsScreen.swift
//  aletheia
//
//  Created by Angelo Carasig on 10/8/2026.
//

import SwiftUI

struct SettingsScreen: View {
    @Environment(\.compositor) private var compositor
    @Environment(\.dimensions) private var dimensions

    @State private var showingTracking = false
    @State private var showingRefresh = false
    @State private var showingMetadataRefresh = false
    @State private var showingMigrations = false
    @State private var showingLogs = false
    @State private var showingImpressions = false

    private enum Layout {
        static let glyphWidth: CGFloat = 28
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: dimensions.spacing.space24) {
                VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                    SectionHeader("Reading")

                    Card(
                        "Tracking",
                        systemImage: "arrow.trianglehead.2.clockwise.rotate.90",
                        detail: connected ?? "Not connected"
                    ) { showingTracking = true }

                    Card(
                        "Library Updates",
                        systemImage: "arrow.clockwise",
                        detail: "When new chapters are checked for"
                    ) { showingRefresh = true }

                    Card(
                        "Metadata Updates",
                        systemImage: "text.append",
                        detail: "How often series details are refreshed"
                    ) { showingMetadataRefresh = true }
                }

                VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                    SectionHeader("Data & Storage")

                    Card(
                        "Recommendations",
                        systemImage: "sparkle.magnifyingglass",
                        detail: "Past recommendations and how they went"
                    ) { showingImpressions = true }

                    Card(
                        "Migrations",
                        systemImage: "externaldrive.badge.timemachine",
                        detail: "Move series in, out, or between sources"
                    ) { showingMigrations = true }
                }

                VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                    SectionHeader("Diagnostics")

                    Card(
                        "Logs",
                        systemImage: "text.alignleft",
                        detail: "What the app recorded, including last launch"
                    ) { showingLogs = true }
                }
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.vertical, dimensions.spacing.space16)
        }
        .scrollEdgeEffectStyle(.soft, for: .bottom)
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(isPresented: $showingTracking) { TrackingScreen() }
        .navigationDestination(isPresented: $showingRefresh) { RefreshSettingsScreen() }
        .navigationDestination(isPresented: $showingMetadataRefresh) {
            MetadataRefreshSettingsScreen()
        }
        .navigationDestination(isPresented: $showingMigrations) { MigrationsScreen() }
        .navigationDestination(isPresented: $showingLogs) { LogScreen() }
        .navigationDestination(isPresented: $showingImpressions) { ImpressionsScreen() }
        .task { compositor.trackers.hydrate() }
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
                    .contentTransition(.opacity)
                    .animation(.settle, value: detail)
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

    private var connected: String? {
        let accounts = compositor.trackers.accounts.keys
        guard !accounts.isEmpty else { return nil }
        return Tracker.allCases
            .filter { accounts.contains($0) }
            .map(\.name)
            .joined(separator: " · ")
    }
}

// MARK: - Previews

#Preview {
    NavigationStack {
        SettingsScreen()
    }
}
