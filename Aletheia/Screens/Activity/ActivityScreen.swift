//
//  ActivityScreen.swift
//  Aletheia
//
//  Created by Angelo Carasig on 5/8/2026.
//

import SwiftUI
import Tagged

private enum ActivityRoute: Hashable {
    case failures
    case downloads
    case updates
    case tracking
    case bookmarks
    case downloadSettings
}

struct ActivityScreen: View {
    @Environment(\.compositor) private var compositor
    @Environment(\.dimensions) private var dimensions

    @State private var vm: ActivityViewModel?
    @State private var stats: StatsViewModel?
    @State private var path = NavigationPath()
    @State private var links = 0

    private enum Layout {
        static let fillOpacity = 0.1
        static let skeletonRows = 3
        static let skeletonRowHeight: CGFloat = 62
    }

    private var phase: LoadPhase {
        if let vm {
            if vm.failure != nil {
                .failed
            } else if vm.snapshot == nil {
                .pending
            } else {
                .content
            }
        } else {
            .pending
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                switch phase {
                case .content:
                    if let snapshot = vm?.snapshot {
                        Status(snapshot)
                            .transition(.opacity)
                    }
                case .failed:
                    if let vm, let failure = vm.failure {
                        UnavailableView(failure.title, systemImage: "exclamationmark.triangle") {
                            Text(failure.message)
                        } actions: {
                            if failure.isRetryable {
                                Button("Try Again") { vm.retry() }
                                    .buttonStyle(.glassProminent)
                            }
                        }
                        .transition(.opacity)
                    }
                default:
                    Skeleton
                        .transition(.opacity)
                }
            }
            .navigationTitle("Activity")
            .toolbarTitleDisplayMode(.large)
            .navigationDestination(for: SeriesEntry.self) { DetailsScreen(entry: $0) }
            .navigationDestination(for: ActivityRoute.self) { route in
                switch route {
                case .failures: FailuresScreen()
                case .downloads: DownloadQueueScreen(downloads: compositor.downloads)
                case .updates: UpdatesScreen()
                case .tracking: TrackingScreen()
                case .bookmarks: PanelBookmarksScreen()
                case .downloadSettings: StorageScreen(atDownloads: true)
                }
            }
            .task {
                guard vm == nil else { return }
                let model = ActivityViewModel(database: compositor.database)
                let stats = StatsViewModel(database: compositor.database)
                vm = model
                self.stats = stats
                model.observe()
                stats.observe()
            }
        }
    }
}

// MARK: - Status

extension ActivityScreen {
    fileprivate func Status(_ snapshot: ActivityViewModel.Snapshot) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: dimensions.spacing.space24) {
                VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                    SectionHeader("Now")

                    Now(snapshot)
                }

                ReadingActivitySection(vm: stats)
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.vertical, dimensions.spacing.space16)
        }
        .scrollIndicators(.hidden)
    }

    private var demoWaiting: Bool {
        #if DEBUG
            DemoMode.holds("activity-wifi")
        #else
            false
        #endif
    }

    fileprivate func Now(_ snapshot: ActivityViewModel.Snapshot) -> some View {
        let refresh = compositor.refresh
        let downloads = compositor.downloads
        let queued = downloads.order.count

        return ActivityNowSection(
            model: .init(
                refresh: refresh.isRunning
                    ? .running(
                        scope: refresh.scope,
                        seriesTitle: refresh.checking.last.map {
                            snapshot.concealed.obscures($0.id, privacy: compositor.privacy)
                                ? BrailleText.encode($0.title) : $0.title
                        },
                        completed: refresh.completed,
                        total: refresh.total
                    )
                    : .idle(lastChecked: snapshot.lastChecked),
                downloads: queued > 0
                    ? .active(
                        chapters: queued,
                        progress: downloads.total > 0
                            ? Double(downloads.completed) / Double(downloads.total)
                            : 0,
                        waiting: downloads.waiting
                    )
                    : .idle(stored: snapshot.downloadedChapters, bytes: snapshot.downloadedBytes),
                failing: snapshot.failingSources,
                signedOut: Tracker.allCases.filter(compositor.trackers.needingSignIn.contains),
                bookmarkedPanels: snapshot.bookmarkedPanels,
                waitingForWiFi: downloads.waiting || demoWaiting
            ),
            onCancelRefresh: { refresh.cancel() },
            onOpenUpdates: {
                links += 1
                path.append(ActivityRoute.updates)
            },
            onOpenDownloads: {
                links += 1
                path.append(ActivityRoute.downloads)
            },
            onOpenDownloadSettings: { path.append(ActivityRoute.downloadSettings) },
            onOpenFailures: { path.append(ActivityRoute.failures) },
            onOpenTracking: { path.append(ActivityRoute.tracking) },
            onOpenBookmarks: {
                links += 1
                Signposts.begin(.panelBookmarksOpen)
                path.append(ActivityRoute.bookmarks)
            }
        )
        .animation(.settle, value: refresh.isRunning)
        .animation(.settle, value: queued > 0)
        .sensoryFeedback(.impact(weight: .light), trigger: links)
        .animation(.settle, value: downloads.waiting)
        .animation(.settle, value: compositor.trackers.needingSignIn)
    }

    fileprivate var Skeleton: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: dimensions.spacing.space24) {
                VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                    SectionHeader("Now")
                        .redacted(reason: .placeholder)

                    VStack(spacing: dimensions.spacing.space8) {
                        ForEach(0..<Layout.skeletonRows, id: \.self) { _ in
                            RoundedRectangle(cornerRadius: dimensions.radius.radius12)
                                .fill(.primary.opacity(Layout.fillOpacity))
                                .frame(height: Layout.skeletonRowHeight)
                        }
                    }
                }

                ReadingActivitySkeleton()
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.vertical, dimensions.spacing.space16)
            .shimmer()
        }
        .scrollDisabled(true)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
