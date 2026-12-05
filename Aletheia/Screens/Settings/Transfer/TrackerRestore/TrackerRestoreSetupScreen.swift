//
//  TrackerRestoreSetupScreen.swift
//  Aletheia
//
//  Created by Angelo Carasig on 17/8/2026.
//

import GRDB
import SwiftUI

extension EnvironmentValues {
    @Entry fileprivate var stepPressed = false
}

private struct StepButtonStyle: ButtonStyle {
    func makeBody(configuration: ButtonStyleConfiguration) -> some View {
        configuration.label
            .environment(\.stepPressed, configuration.isPressed)
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(.spring(response: 0.2, dampingFraction: 0.8), value: configuration.isPressed)
    }
}

struct TrackerRestoreSetupScreen: View {
    var onFinish: () -> Void

    @State private var selectedTracker: Tracker?
    @State private var composer: MigrationComposer<TrackerImportEntry>?
    @State private var showingQueue = false
    @State private var connecting = false
    @State private var pushes = 0
    @State private var facts: [String: MigrationSourceFacts] = [:]

    @Environment(\.compositor) private var compositor
    @Environment(\.dimensions) private var dimensions
    @Environment(\.stepPressed) private var pressed

    private enum Layout {
        static let overlineTracking: CGFloat = 1.2
    }

    private static let bulkListable: Set<Tracker> = [.anilist, .myAnimeList, .mangaBaka]

    var body: some View {
        TrackerStep
            .sensoryFeedback(.impact(weight: .light), trigger: pushes)
            .task { facts = await MigrationSourceFacts.load(from: compositor.database) }
            .task {
                guard selectedTracker == nil else { return }
                selectedTracker = restorableTrackers.first
            }
            .task(id: selectedTracker) {
                guard let selectedTracker else {
                    composer = nil
                    return
                }
                composer = MigrationComposer(
                    source: LiveTrackerImportSource(
                        tracker: selectedTracker, trackers: compositor.trackers),
                    searching: LiveMigrationSearcher(),
                    committing: LiveTrackerRestoreCommitter(
                        database: compositor.database,
                        registry: compositor.registry,
                        refresher: compositor.refresh,
                        trackers: compositor.trackers,
                        tracker: selectedTracker
                    ),
                    registry: compositor.registry,
                    precheck: { [database = compositor.database] entries in
                        await Self.alreadyLinkedRemoteIds(
                            among: entries.map(\.id), tracker: selectedTracker, database: database)
                    },
                    precheckLabel: "Already Linked"
                )
            }
    }

    private var signedInTrackers: [Tracker] {
        Tracker.allCases.filter { compositor.trackers.accounts[$0] != nil }
    }

    private var listableTrackers: [Tracker] {
        signedInTrackers.filter { Self.bulkListable.contains($0) }
    }

    private var restorableTrackers: [Tracker] {
        listableTrackers.filter { !compositor.trackers.needingSignIn.contains($0) }
    }

    private static func alreadyLinkedRemoteIds(
        among remoteIds: [Int64],
        tracker: Tracker,
        database: DatabaseClient
    ) async -> Set<Int64> {
        guard !remoteIds.isEmpty else { return [] }

        let rows = try? await database.reader.read { db in
            try SeriesTrackerRecord
                .filter(SeriesTrackerRecord.Columns.tracker == tracker.rawValue)
                .filter(remoteIds.contains(SeriesTrackerRecord.Columns.remoteId))
                .fetchAll(db)
        }
        return Set((rows ?? []).map(\.remoteId))
    }

    private var TrackerStep: some View {
        TrackerStepContent
            .modifier(
                Chrome(
                    title: "Restore from Tracker",
                    subtitle: Text("Choose which tracker to pull your library from"),
                    onClose: onFinish
                ) {
                    if let composer {
                        NavigationLink {
                            SourcesStep(composer)
                        } label: {
                            Step(
                                overline: "Next", title: "Sources", glyph: "arrow.right",
                                tone: .brand)
                        }
                        .buttonStyle(StepButtonStyle())
                        .simultaneousGesture(TapGesture().onEnded { pushes += 1 })
                    }
                }
            )
            .navigationDestination(isPresented: $connecting) {
                TrackingScreen()
                    .containerBackground(.clear, for: .navigation)
            }
    }

    @ViewBuilder
    private var TrackerStepContent: some View {
        if listableTrackers.isEmpty {
            NoAccounts
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                    ForEach(listableTrackers) { tracker in
                        TrackerRow(tracker)
                    }
                    .sensoryFeedback(.selection, trigger: selectedTracker)
                }
                .padding(.horizontal, dimensions.screenMargin)
                .padding(.top, dimensions.spacing.space8)
                .padding(.bottom, dimensions.spacing.space48)
                .animation(.settle, value: selectedTracker)
            }
            .task {
                compositor.trackers.refreshCounts()
                await compositor.trackers.refreshProfiles()
            }
        }
    }

    @ViewBuilder
    private var NoAccounts: some View {
        if signedInTrackers.isEmpty {
            UnavailableView("No Accounts Connected", systemImage: "person.crop.circle.badge.plus") {
                Text("Connect a tracker to restore your library from its list.")
            } actions: {
                Button("Connect an Account") {
                    pushes += 1
                    connecting = true
                }
                .buttonStyle(.glassProminent)
            }
        } else {
            UnavailableView(
                "No Trackers Support Restore", systemImage: "person.crop.circle.badge.plus"
            ) {
                Text(
                    "None of your connected trackers can share their list yet. Connect another tracker to restore from its list."
                )
            } actions: {
                Button("Connect an Account") {
                    pushes += 1
                    connecting = true
                }
                .buttonStyle(.glassProminent)
            }
        }
    }

    private func TrackerRow(_ tracker: Tracker) -> some View {
        let restorable = restorableTrackers.contains(tracker)

        return TrackingCard(
            tracker: tracker,
            account: compositor.trackers.accounts[tracker],
            summary: compositor.trackers.summaries[tracker],
            needsSignIn: !restorable,
            selected: restorable && selectedTracker == tracker
        )
        .contentShape(.rect)
        .tappable {
            guard restorable else { return }
            selectedTracker = tracker
        }
    }

    private func SourcesStep(_ composer: MigrationComposer<TrackerImportEntry>) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                ForEach(composer.availableSources, id: \.descriptor.slug) { source in
                    SourceRow(composer, source)
                }

                Text("Every entry gets searched on these sources.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.top, dimensions.spacing.space8)
            .padding(.bottom, dimensions.spacing.space48)
        }
        .modifier(
            Chrome(
                title: "Sources",
                subtitle: Text(
                    "^[\(composer.selectedSourceSlugs.count) source](inflect: true) selected"),
                onClose: onFinish
            ) {
                StartButton(composer)
            }
        )
        .navigationDestination(isPresented: $showingQueue) {
            if let selectedTracker {
                MigrationScreen(
                    composer: composer,
                    title: "Restoring",
                    from: "From \(selectedTracker.name)",
                    action: "Restore",
                    unsaved: "added to your library",
                    loading: "Fetching your list from \(selectedTracker.name).",
                    onFinish: onFinish
                ) { row in
                    TrackerRestoreSavedSummary(entry: row.entry, tracker: selectedTracker)
                }
            }
        }
    }

    private func SourceRow(_ composer: MigrationComposer<TrackerImportEntry>, _ source: Source)
        -> some View
    {
        let selected = composer.selectedSourceSlugs.contains(source.descriptor.slug)

        return MigrationSourceRow(
            source: source, facts: facts[source.descriptor.slug], selected: selected
        )
        .contentShape(.rect)
        .tappable { composer.toggleSource(source.descriptor.slug) }
        .sensoryFeedback(.selection, trigger: selected)
    }

    private func StartButton(_ composer: MigrationComposer<TrackerImportEntry>) -> some View {
        let canStart = !composer.selectedSourceSlugs.isEmpty

        return Button {
            pushes += 1
            showingQueue = true
        } label: {
            Step(overline: "Start", title: "Restoring", glyph: "arrow.right", tone: .brand)
        }
        .buttonStyle(StepButtonStyle())
        .disabled(!canStart)
        .opacity(canStart ? 1 : 0.5)
    }

    private func Step(
        overline: String,
        title: String,
        glyph: String,
        tone: Palette.Tone
    ) -> some View {
        HStack(spacing: dimensions.spacing.space12) {
            VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                Text(overline.uppercased())
                    .font(.caption2)
                    .fontWeight(.semibold)
                    .tracking(Layout.overlineTracking)
                    .foregroundStyle(.secondary)

                Text(title)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .contentTransition(.opacity)
            }

            Spacer(minLength: 0)

            Image(systemName: glyph)
                .font(.subheadline)
                .fontWeight(.semibold)
                .scaleEffect(x: pressed ? 1.15 : 1, y: 1, anchor: .leading)
                .animation(.spring(response: 0.25, dampingFraction: 0.6), value: pressed)
        }
        .foregroundStyle(tone.text)
        .padding(.horizontal, dimensions.spacing.space16)
        .padding(.vertical, dimensions.spacing.space12)
        .frame(minHeight: dimensions.touchTarget)
        .background(
            tone.subtle,
            in: .rect(cornerRadius: dimensions.radius.radius12, style: .continuous)
        )
        .contentShape(.rect)
    }

    private struct Chrome<Footer: View>: ViewModifier {
        let title: String
        let subtitle: Text
        var onClose: () -> Void
        @ViewBuilder var footer: () -> Footer

        @Environment(\.dimensions) private var dimensions

        func body(content: Content) -> some View {
            content
                .navigationTitle(title)
                .navigationSubtitle(subtitle)
                .navigationBarTitleDisplayMode(.inline)
                .safeAreaInset(edge: .bottom) {
                    footer()
                        .padding(.horizontal, dimensions.screenMargin)
                        .padding(.bottom, dimensions.spacing.space8)
                }
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Close", systemImage: "xmark", action: onClose)
                            .labelStyle(.iconOnly)
                    }
                }
        }
    }
}
