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
    @State private var showingBackup = false
    @State private var showingLogs = false
    @State private var showingRecommendations = false
    @State private var showingCollectionSettings = false
    @State private var showingSourceSettings = false
    @State private var showingChangelog = false
    @State private var showingAcknowledgements = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: dimensions.spacing.space24) {
                VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                    SectionHeader("Library")

                    SettingsCard(
                        title: "Manage Sources",
                        systemImage: "puzzlepiece.extension",
                        detail: "Pin, disable, and per-source privacy"
                    ) { showingSourceSettings = true }

                    SettingsCard(
                        title: "Collections",
                        systemImage: "rectangle.stack.badge.person.crop",
                        detail: "Group your library, and choose what stays private"
                    ) { showingCollectionSettings = true }

                    SettingsCard(
                        title: "Chapter Updates",
                        systemImage: "arrow.clockwise",
                        detail: "How often sources are checked for new chapters"
                    ) { showingRefresh = true }

                    SettingsCard(
                        title: "Detail Updates",
                        systemImage: "text.append",
                        detail: "When covers, descriptions and status refresh"
                    ) { showingMetadataRefresh = true }

                    SettingsCard(
                        title: "Backup & Transfer",
                        systemImage: "externaldrive.badge.timemachine",
                        detail: "Back up, bring in, or move between sources"
                    ) { showingBackup = true }
                }

                VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                    SectionHeader("Reading")

                    SettingsCard(
                        title: "Tracking",
                        systemImage: "arrow.trianglehead.2.clockwise.rotate.90",
                        detail: connected ?? "Sign in to sync your progress"
                    ) { showingTracking = true }

                    SettingsCard(
                        title: "Translations",
                        systemImage: "translate",
                        detail: "Which languages can be translated while reading"
                    ) { showingTranslation = true }

                    SettingsCard(
                        title: "Recommendations",
                        systemImage: "sparkle.magnifyingglass",
                        detail: "How series get suggested, and what came of it"
                    ) { showingRecommendations = true }
                }

                VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                    SectionHeader("About")

                    SettingsCard(
                        title: "Logs",
                        systemImage: "text.alignleft",
                        detail: "What the app recorded, including last launch"
                    ) { showingLogs = true }

                    SettingsCard(
                        title: "Changelog",
                        systemImage: "sparkles",
                        detail: "Release notes"
                    ) { showingChangelog = true }

                    SettingsCard(
                        title: "Acknowledgements",
                        systemImage: "hands.clap",
                        detail: "Who supplies the series data you see"
                    ) { showingAcknowledgements = true }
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
        .navigationDestination(isPresented: $showingBackup) { MigrationsScreen() }
        .navigationDestination(isPresented: $showingLogs) { LogScreen() }
        .navigationDestination(isPresented: $showingRecommendations) { RecommendationsScreen() }
        .navigationDestination(isPresented: $showingCollectionSettings) {
            CollectionSettingsListScreen()
        }
        .navigationDestination(isPresented: $showingSourceSettings) { SourceSettingsListScreen() }
        .navigationDestination(isPresented: $showingChangelog) { ChangelogScreen() }
        .navigationDestination(isPresented: $showingAcknowledgements) { AcknowledgementsScreen() }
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
