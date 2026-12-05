//
//  SettingsScreen.swift
//  Aletheia
//
//  Created by Angelo Carasig on 10/8/2026.
//

import SwiftUI

struct SettingsScreen: View {
    @Environment(\.compositor) private var compositor
    @Environment(\.dimensions) private var dimensions

    @State private var route: Door?
    @State private var pushes = 0
    @State private var query = ""

    private enum Area: String, CaseIterable, Identifiable {
        case reading = "Reading"
        case sources = "Sources"
        case library = "Library"
        case data = "Data"
        case about = "About"

        var id: Self { self }
    }

    private enum Door: CaseIterable, Identifiable, Hashable {
        case reader, tracking, translations, recommendations
        case manageSources, sourceLists
        case collections, chapterUpdates, detailUpdates
        case storage, backup, performance
        case logs, changelog, acknowledgements
        #if DEBUG
            case developer
        #endif

        var id: Self { self }

        var area: Area {
            switch self {
            case .reader, .tracking, .translations, .recommendations: .reading
            case .manageSources, .sourceLists: .sources
            case .collections, .chapterUpdates, .detailUpdates: .library
            case .storage, .backup, .performance: .data
            case .logs, .changelog, .acknowledgements: .about
            #if DEBUG
                case .developer: .about
            #endif
            }
        }

        var title: String {
            switch self {
            case .reader: "Reader"
            case .tracking: "Tracking"
            case .translations: "Translations"
            case .recommendations: "Recommendations"
            case .manageSources: "Manage Sources"
            case .sourceLists: "Source Lists"
            case .collections: "Collections"
            case .chapterUpdates: "Chapter Updates"
            case .detailUpdates: "Detail Updates"
            case .storage: "Storage"
            case .backup: "Backup & Transfer"
            case .performance: "Performance"
            case .logs: "Logs"
            case .changelog: "Changelog"
            case .acknowledgements: "Acknowledgements"
            #if DEBUG
                case .developer: "Developer"
            #endif
            }
        }

        var glyph: String {
            switch self {
            case .reader: "book.pages"
            case .tracking: "arrow.trianglehead.2.clockwise.rotate.90"
            case .translations: "translate"
            case .recommendations: "sparkle.magnifyingglass"
            case .manageSources: "puzzlepiece.extension"
            case .sourceLists: "list.bullet.rectangle"
            case .collections: "rectangle.stack.badge.person.crop"
            case .chapterUpdates: "arrow.clockwise"
            case .detailUpdates: "text.append"
            case .storage: "internaldrive"
            case .backup: "externaldrive.badge.timemachine"
            case .performance: "gauge.with.dots.needle.67percent"
            case .logs: "text.alignleft"
            case .changelog: "sparkles"
            case .acknowledgements: "hands.clap"
            #if DEBUG
                case .developer: "hammer"
            #endif
            }
        }

        var detail: String {
            switch self {
            case .reader: "Reading controls and privacy"
            case .tracking: "Sign in to sync your progress"
            case .translations: "Engines, languages and panel detection"
            case .recommendations: "Suggestions based on what series are about"
            case .manageSources: "Per-source privacy and controls"
            case .sourceLists: "Where your sources come from"
            case .collections: "Control and group your library"
            case .chapterUpdates: "Checking for new chapters in the background"
            case .detailUpdates: "How series details stay up to date"
            case .storage: "What's on this device, and what to clear"
            case .backup: "Back up, bring in, or move between sources"
            case .performance: "How fast the app runs on this device"
            case .logs: "Recent activity and errors"
            case .changelog: "What changed in each release"
            case .acknowledgements: "Who supplies the series data you see"
            #if DEBUG
                case .developer: "Install sources from a local index"
            #endif
            }
        }

        var keywords: String {
            switch self {
            case .reader:
                "reading incognito private privacy hide history progress sessions trackers stats activity"
            case .tracking: "anilist myanimelist mangabaka sync account"
            case .translations: "translate ocr language deepl google"
            case .recommendations: "similar suggestions model download"
            case .manageSources: "face id hide search privacy"
            case .sourceLists: "repository index install"
            case .collections: "smart filter rule privacy face id"
            case .chapterUpdates: "refresh background interval skip"
            case .detailUpdates: "metadata synopsis cover refresh"
            case .storage: "space disk downloads clear cache purge delete"
            case .backup: "export import restore migrate tracker move"
            case .performance: "speed launch freeze hang memory metrics diagnostics"
            case .logs: "debug errors diagnostics"
            case .changelog: "version release notes"
            case .acknowledgements: "credits license attribution"
            #if DEBUG
                case .developer: "debug local"
            #endif
            }
        }

        func matches(_ query: String) -> Bool {
            let haystack = "\(area.rawValue) \(title) \(detail) \(keywords)"
            return query.split(separator: " ").allSatisfy {
                haystack.localizedCaseInsensitiveContains($0)
            }
        }
    }

    private var trimmed: String {
        query.trimmingCharacters(in: .whitespaces)
    }

    private var visible: [Door] {
        trimmed.isEmpty ? Door.allCases : Door.allCases.filter { $0.matches(trimmed) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: dimensions.spacing.space24) {
                if visible.isEmpty {
                    UnavailableView.search(text: trimmed)
                        .frame(maxWidth: .infinity)
                        .padding(.top, dimensions.spacing.space32)
                } else {
                    ForEach(Area.allCases) { area in
                        let doors = visible.filter { $0.area == area }
                        if !doors.isEmpty {
                            VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                                SectionHeader(area.rawValue)

                                ForEach(doors) { door in
                                    SettingsCard(
                                        title: door.title,
                                        systemImage: door.glyph,
                                        detail: door.detail
                                    ) {
                                        pushes += 1
                                        route = door
                                    }
                                }
                            }
                        }
                    }

                    if trimmed.isEmpty { Footer }
                }
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.vertical, dimensions.spacing.space16)
        }
        .searchable(
            text: $query, placement: .navigationBarDrawer(displayMode: .always),
            prompt: "Search settings"
        )
        .autocorrectionDisabled()
        .textInputAutocapitalization(.never)
        .navigationTitle("Settings")
        .toolbarTitleDisplayMode(.large)
        .animation(.smooth, value: visible)
        .scrollIndicators(.hidden)
        .navigationDestination(item: $route) { door in
            Screen(door)
                .scrollIndicators(door == .backup || door == .logs ? .automatic : .hidden)
        }
        .sensoryFeedback(.impact(weight: .light), trigger: pushes)
        .endsInterval(.settingsOpen, when: true)
        .task { compositor.trackers.hydrate() }
    }

    @ViewBuilder
    private func Screen(_ door: Door) -> some View {
        switch door {
        case .reader: ReaderPreferencesScreen()
        case .tracking: TrackingScreen()
        case .translations: TranslationScreen()
        case .recommendations: RecommendationsScreen()
        case .manageSources: SourceSettingsListScreen()
        case .sourceLists: SourceListsScreen()
        case .collections: CollectionSettingsListScreen()
        case .chapterUpdates: RefreshSettingsScreen()
        case .detailUpdates: MetadataRefreshSettingsScreen()
        case .storage: StorageScreen()
        case .backup: MigrationsScreen()
        case .performance: PerformanceScreen()
        case .logs: LogScreen()
        case .changelog: ChangelogScreen()
        case .acknowledgements: AcknowledgementsScreen()
        #if DEBUG
            case .developer: DeveloperScreen()
        #endif
        }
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
        .tappable {
            pushes += 1
            route = .changelog
        }
        .frame(maxWidth: .infinity)
    }
}
