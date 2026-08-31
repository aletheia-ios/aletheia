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
    @State private var showingTranslation = false
    @State private var showingMigrations = false
    @State private var showingLogs = false
    @State private var showingRecommendations = false
    @State private var showingCollectionSettings = false
    @State private var showingSourceSettings = false
    @State private var showingChangelog = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: dimensions.spacing.space24) {
                VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                    SectionHeader("Reading")

                    SettingsCard(
                        title: "Tracking",
                        systemImage: "arrow.trianglehead.2.clockwise.rotate.90",
                        detail: connected ?? "Not connected"
                    ) { showingTracking = true }

                    SettingsCard(
                        title: "Library Updates",
                        systemImage: "arrow.clockwise",
                        detail: "When new chapters are checked for"
                    ) { showingRefresh = true }

                    SettingsCard(
                        title: "Metadata Updates",
                        systemImage: "text.append",
                        detail: "How often series details are refreshed"
                    ) { showingMetadataRefresh = true }

                    SettingsCard(
                        title: "Translation",
                        systemImage: "translate",
                        detail: "Which languages can be translated while reading"
                    ) { showingTranslation = true }
                }

                VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                    SectionHeader("Privacy")

                    SettingsCard(
                        title: "Collections",
                        systemImage: "rectangle.stack.badge.person.crop",
                        detail: "Group your library, and choose what stays private"
                    ) { showingCollectionSettings = true }

                    SettingsCard(
                        title: "Sources",
                        systemImage: "puzzlepiece.extension",
                        detail: "Where series come from, and what stays private"
                    ) { showingSourceSettings = true }
                }

                VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                    SectionHeader("Data & Storage")

                    SettingsCard(
                        title: "Recommendations",
                        systemImage: "sparkle.magnifyingglass",
                        detail: "Which model to use, and what came of it"
                    ) { showingRecommendations = true }

                    SettingsCard(
                        title: "Migrations",
                        systemImage: "externaldrive.badge.timemachine",
                        detail: "Move series in, out, or between sources"
                    ) { showingMigrations = true }
                }

                VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                    SectionHeader("Diagnostics")

                    SettingsCard(
                        title: "Logs",
                        systemImage: "text.alignleft",
                        detail: "What the app recorded, including last launch"
                    ) { showingLogs = true }
                }

                VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                    SectionHeader("Changelog")

                    SettingsCard(
                        title: "What's New",
                        systemImage: "sparkles",
                        detail: "Release notes"
                    ) { showingChangelog = true }
                }

                Footer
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
        .navigationDestination(isPresented: $showingTranslation) { TranslationScreen() }
        .navigationDestination(isPresented: $showingMigrations) { MigrationsScreen() }
        .navigationDestination(isPresented: $showingLogs) { LogScreen() }
        .navigationDestination(isPresented: $showingRecommendations) { RecommendationsScreen() }
        .navigationDestination(isPresented: $showingCollectionSettings) {
            CollectionSettingsListScreen()
        }
        .navigationDestination(isPresented: $showingSourceSettings) { SourceSettingsListScreen() }
        .navigationDestination(isPresented: $showingChangelog) { ChangelogScreen() }
        .task { compositor.trackers.hydrate() }
    }

    private var Footer: some View {
        HStack(spacing: dimensions.spacing.space4) {
            Text(Constants.App.name)
                .foregroundStyle(.muted)

            if let version = Constants.App.versionLabel {
                Text(version)
                    .fontWeight(.medium)
                    .monospacedDigit()
                    .foregroundStyle(.textPrimary)
            }
        }
        .font(.caption)
        .padding(.top, dimensions.spacing.space8)
        .contentShape(.rect)
        .tappable { showingChangelog = true }
        .frame(maxWidth: .infinity)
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
