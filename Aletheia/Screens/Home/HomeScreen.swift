//
//  HomeScreen.swift
//  Aletheia
//
//  Created by Angelo Carasig on 5/8/2026.
//

import Kingfisher
import SwiftUI
import Tagged

struct HomeScreen: View {
    @Environment(\.compositor) private var compositor
    @Environment(\.dimensions) private var dimensions
    @Environment(\.router) private var router

    @State private var vm: HomeViewModel?

    @Namespace private var zoom
    @State private var path = NavigationPath()
    @State private var deletingPanel: PanelBookmarkRecord?
    @State private var scrolled = false
    @State private var detailsOpens = 0
    @State private var toolbarPushes = 0
    @State private var panels: PanelBookmarksViewModel?
    @State private var openedFromLaunch = false
    @State private var backupUnreachable = false
    @State private var addedPosition = ScrollPosition(idType: SeriesRecord.ID.self)
    @State private var addedWidth: CGFloat = 0

    @State private var announcing: String?

    private var isDemo: Bool {
        #if DEBUG
        DemoStore.shared != nil
        #else
        false
        #endif
    }

    private var showsBackupBanner: Bool {
        #if DEBUG
        !isDemo || DemoMode.banner?.hasPrefix("backup-") == true
        #else
        true
        #endif
    }

    private func shown(_ name: String, _ real: Int) -> Int {
        #if DEBUG
        DemoMode.shows(name) ? 2 : real
        #else
        real
        #endif
    }

    private var backupFailed: Bool {
        #if DEBUG
        if let forced = DemoMode.banner, forced.hasPrefix("backup-") { return forced == "backup-not-running" }
        #endif

        return compositor.backups.failure != nil || backupUnreachable
    }

    private var backupOverdue: Bool {
        #if DEBUG
        if let forced = DemoMode.banner, forced.hasPrefix("backup-") { return forced == "backup-overdue" }
        #endif

        return compositor.backups.isOverdue
    }

    private var backupNext: Date? {
        #if DEBUG
        if let forced = DemoMode.banner, forced.hasPrefix("backup-") {
            return forced == "backup-next" ? Date.now.addingTimeInterval(3 * 3600) : nil
        }
        #endif

        return compositor.backups.nextDate
    }

    private var shownAnnouncement: String? {
        #if DEBUG
        DemoMode.shows("release") ? Constants.App.version : announcing
        #else
        announcing
        #endif
    }

    private func announceRelease() {
        guard phase == .content || phase == .empty, !isDemo else { return }

        let stored = UserDefaults.standard.string(forKey: Preferences.Key.announcedVersion)
        guard stored != Constants.App.version else { return }

        UserDefaults.standard.set(Constants.App.version, forKey: Preferences.Key.announcedVersion)

        if Changelog.announces(
            stored: stored, current: Constants.App.version, hasLibrary: phase == .content)
        {
            announcing = Constants.App.version
        }
    }

    static let openSeriesFlag = "AletheiaOpenSeries"

    @concurrent
    nonisolated private static func backupFolderUnreachable() async -> Bool {
        BackupLocation.isUnreachableNow
    }

    init(vm: HomeViewModel? = nil) {
        _vm = State(initialValue: vm)
    }

    private struct ReadingTarget: Identifiable, Hashable {
        let seriesId: SeriesRecord.ID
        let chapterId: ChapterRecord.ID
        var id: ChapterRecord.ID { chapterId }
    }

    private enum Route: Hashable {
        case updates
        case failures
        case frozenCollections
        case autoBackup
        case settings
        case reading(ReadingTarget)
        case panels
        case panel(PanelBookmarkRecord.ID)
        case changelog
    }

    private enum Layout {
        static let addedColumns = 3
        static let addedPages = 7
        static let panelColumns = 3
        static let panelLimit = 8
        static let panelAspect: CGFloat = 11 / 16
        static let skeletonUpdates = 3
        static let skeletonFillOpacity = 0.1
        static let skeletonTitle = "Placeholder series title"
        static let skeletonAuthor = "Author name"
        static let skeletonFacts = "Chapter 10 of 40"
        static let backupTick: TimeInterval = 60
        static let emptyFillOpacity = 0.05
        static let heroOverlap = Dimensions.Spacing.space20
    }

    private var hasHero: Bool {
        phase == .content && !(vm?.continueReading.isEmpty ?? true)
    }

    private var phase: LoadPhase {
        if let vm {
            if vm.failure != nil {
                .failed
            } else if vm.snapshot == nil {
                .pending
            } else if vm.isEmpty {
                .empty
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
                    if let vm {
                        Content(vm)
                            .accessibilityIdentifier("home.content")
                            .transition(.opacity)
                    }
                case .empty:
                    Empty
                        .transition(.opacity)
                case .failed:
                    if let vm, let failure = vm.failure {
                        Unavailable(failure)
                            .transition(.opacity)
                    }
                default:
                    Skeleton
                        .transition(.opacity)
                }
            }
            .animation(.settle, value: phase)
            .endsInterval(.homeReady, when: phase != .pending)
            .wallpaper()
            .navigationTitle("Home")
            .navigationSubtitle(Constants.App.versionLabel ?? "")
            .toolbarTitleDisplayMode(.inlineLarge)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Image(systemName: "person.crop.circle")
                        .tappable {
                            toolbarPushes += 1
                            Signposts.begin(.settingsOpen)
                            path.append(Route.settings)
                        }
                        .accessibilityLabel("Settings")
                }
            }
            .navigationDestination(for: SeriesEntry.self) { DetailsScreen(entry: $0) }
            .sensoryFeedback(.impact(weight: .medium), trigger: detailsOpens)
            .sensoryFeedback(.impact(weight: .light), trigger: toolbarPushes)
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .updates: UpdatesScreen()
                case .failures: FailuresScreen()
                case .frozenCollections: CollectionFailuresScreen()
                case .autoBackup: AutoBackupScreen()
                case .settings: SettingsScreen()
                case .reading(let target):
                    ReaderScreen(seriesId: target.seriesId, chapterId: target.chapterId)
                case .panels:
                    if let panels { PanelBookmarksScreen(vm: panels) }
                case .panel(let id):
                    if let panels, let bookmark = panels.bookmarks.first(where: { $0.id == id }) {
                        PanelBookmarkDetailScreen(bookmark: bookmark, vm: panels)
                    }
                case .changelog: ChangelogScreen()
                }
            }
            .task(id: phase) { announceRelease() }
            .task {
                guard vm == nil else { return }
                let model = HomeViewModel(
                    database: compositor.database,
                    assets: compositor.assets,
                    registry: compositor.registry
                )
                vm = model
                model.observe()
                await model.checkSourceUpdates(lists: compositor.lists)
            }
            .task {
                guard !openedFromLaunch else { return }
                openedFromLaunch = true
                let id = Int64(UserDefaults.standard.integer(forKey: Self.openSeriesFlag))
                guard id > 0 else { return }
                path.append(SeriesEntry.library(SeriesRecord.ID(rawValue: id)))
            }
            .task {
                guard panels == nil else { return }
                let model = PanelBookmarksViewModel(
                    database: compositor.database, assets: compositor.assets)
                panels = model
                model.observe()
            }
            .onAppear {
                vm?.observe()
                Task { await vm?.checkSourceUpdates(lists: compositor.lists) }
                Task { backupUnreachable = await Self.backupFolderUnreachable() }
            }
            .onDisappear { vm?.pause() }
        }
        .alert(
            "Delete Panel?",
            isPresented: Binding(
                get: { deletingPanel != nil }, set: { if !$0 { deletingPanel = nil } }),
            presenting: deletingPanel
        ) { bookmark in
            Button("Delete", role: .destructive) {
                Task { await panels?.delete(bookmark) }
            }
            Button("Cancel", role: .cancel) { deletingPanel = nil }
        } message: { _ in
            Text("This deletes the saved image and its note. It can't be undone.")
        }
    }
}

// MARK: - Content

extension HomeScreen {
    fileprivate func Content(_ vm: HomeViewModel) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: dimensions.spacing.space20) {
                let continueReading = vm.continueReading
                if !continueReading.isEmpty {
                    HeroCarousel(
                        entries: continueReading,
                        onContinue: { entry in
                            path.append(
                                Route.reading(
                                    ReadingTarget(
                                        seriesId: entry.id, chapterId: entry.target.chapterId)))
                        },
                        onDetails: { entry in
                            detailsOpens += 1
                            path.append(SeriesEntry.library(entry.id))
                        }
                    )
                    .padding(.bottom, -Layout.heroOverlap)
                }

                Group {
                    let failing = shown("failing", vm.failingSources)

                    if failing > 0 {
                        FailingBanner(failing)
                    }

                    let unsynced = shown("stalled", vm.failingTrackers + compositor.trackers.strandedSeries)

                    if unsynced > 0 {
                        StalledBanner(unsynced)
                    }

                    let frozen = shown("frozen", compositor.rules.count)

                    if frozen > 0 {
                        FrozenBanner(frozen)
                    }

                    let outdated = shown("updates", vm.sourceUpdates)

                    if outdated > 0 {
                        SourceUpdatesBanner(outdated)
                    }

                    if showsBackupBanner,
                        backupFailed || backupOverdue || backupNext != nil
                    {
                        BackupBanner
                    }

                    if let announcing = shownAnnouncement {
                        ReleaseBanner(announcing)
                    }

                    let added = vm.recentlyAdded
                    let settled = !added.isEmpty

                    VStack(alignment: .leading, spacing: dimensions.spacing.space40) {
                        if continueReading.isEmpty, settled {
                            ContinueEmpty
                        }

                        let updates = vm.updates
                        if !updates.isEmpty {
                            UpdatesSection(updates)
                        } else if settled {
                            UpdatesEmpty
                        }

                        if let panels, !panels.bookmarks.isEmpty {
                            PanelsSection(panels)
                        }

                        if !added.isEmpty {
                            AddedSection(entries: added)
                        }
                    }
                }
            }
            .padding(.bottom, dimensions.spacing.space40)
            .padding(.top, hasHero ? 0 : dimensions.spacing.space20)
        }
        .scrollIndicators(.hidden)
        .ignoresSafeArea(.container, edges: hasHero ? .top : [])
        .onScrollGeometryChange(for: Bool.self) {
            $0.contentOffset.y + $0.contentInsets.top > 0
        } action: { _, scrolled in
            self.scrolled = scrolled
        }
        .scrollEdgeEffectHidden(hasHero && !scrolled, for: .top)
        .toolbarBackgroundVisibility(hasHero && !scrolled ? .hidden : .automatic, for: .navigationBar)
    }

    fileprivate var ContinueEmpty: some View {
        Section(
            title: "Continue Reading",
            message: "Series you open from your library are listed here."
        )
    }

    fileprivate var UpdatesEmpty: some View {
        Section(
            title: "New Chapters",
            message: "New chapters from your sources land here after a refresh."
        )
    }

    fileprivate func Section(title: String, message: String) -> some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space16) {
            SectionHeader(title)

            Text(message)
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(dimensions.spacing.space12)
                .background(
                    .primary.opacity(Layout.emptyFillOpacity),
                    in: .rect(cornerRadius: dimensions.radius.radius12, style: .continuous)
                )
        }
        .padding(.horizontal, dimensions.screenMargin)
    }

    fileprivate func UpdatesSection(_ updates: [HomeViewModel.UpdateEntry]) -> some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space16) {
            SectionHeader(title: "New Chapters") {
                Button("See All") { path.append(Route.updates) }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(minHeight: dimensions.touchTarget)
                    .buttonStyle(.plain)
                    .accessibilityHint("Opens all new chapters")
            }

            GlassEffectContainer(spacing: dimensions.spacing.space16) {
                VStack(spacing: dimensions.spacing.space16) {
                    ForEach(updates) { entry in
                        NavigationLink {
                            DetailsScreen(entry: .library(entry.id))
                                .navigationTransition(
                                    .zoom(sourceID: "updates-\(entry.id)", in: zoom))
                        } label: {
                            UpdateCard(
                                title: entry.title,
                                cover: entry.cover,
                                count: entry.count,
                                latest: entry.latest,
                                authors: entry.authors,
                                sources: entry.sources,
                                totalChapters: entry.totalChapters,
                                readChapters: entry.readChapters,
                                next: entry.target.number,
                                zoom: ZoomSource(id: "updates-\(entry.id)", namespace: zoom),
                                sourceID: entry.sourceId
                            )
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .simultaneousGesture(TapGesture().onEnded { detailsOpens += 1 })
                        .contextMenu {
                            UpdateCard.Actions(
                                target: entry.target,
                                onRead: {
                                    path.append(
                                        Route.reading(
                                            ReadingTarget(
                                                seriesId: entry.id,
                                                chapterId: entry.target.chapterId)))
                                },
                                onMarkRead: { Task { await vm?.markNewRead([entry.id]) } })
                        }
                    }
                }
            }
        }
        .padding(.horizontal, dimensions.screenMargin)
    }

    fileprivate func FailingBanner(_ count: Int) -> some View {
        Banner(
            "^[\(count) source](inflect: true) couldn't update",
            message: "Their series aren't getting new chapters",
            systemImage: "exclamationmark.triangle.fill",
            action: { path.append(Route.failures) }
        )
        .padding(.horizontal, dimensions.screenMargin)
        .accessibilityHint("Opens the list of sources needing attention")
    }

    fileprivate func StalledBanner(_ count: Int) -> some View {
        Banner(
            count == 1 ? "1 series isn't syncing" : "\(count) series aren't syncing",
            message: "Your progress hasn't reached the tracker yet",
            systemImage: "app.connected.to.app.below.fill",
            action: { path.append(Route.failures) }
        )
        .padding(.horizontal, dimensions.screenMargin)
        .accessibilityHint("Opens the list of failures")
    }

    fileprivate var BackupBanner: some View {
        TimelineView(.periodic(from: .now, by: Layout.backupTick)) { _ in
            BackupBannerContent
        }
    }

    @ViewBuilder
    fileprivate var BackupBannerContent: some View {
        if backupFailed {
            Banner(
                "Backups aren't running",
                message: backupUnreachable
                    ? "Choose your backup folder again to restart them"
                    : "See what went wrong in backup settings",
                systemImage: "externaldrive.badge.exclamationmark",
                action: { path.append(Route.autoBackup) }
            )
            .padding(.horizontal, dimensions.screenMargin)
            .accessibilityHint("Opens automatic backup settings")
        } else if backupOverdue {
            Banner(
                "Backup is overdue",
                message: "iOS runs it when it can, or when you next open the app",
                systemImage: "externaldrive.badge.timemachine",
                action: { path.append(Route.autoBackup) }
            )
            .padding(.horizontal, dimensions.screenMargin)
            .accessibilityHint("Opens automatic backup settings")
        } else if let next = backupNext {
            Banner(
                title: Text("Next backup \(next.formatted(.relative(presentation: .named)))"),
                message: Text("Saved to the backup folder"),
                systemImage: "externaldrive.badge.timemachine",
                tone: .brand,
                progress: compositor.backups.progress,
                action: { path.append(Route.autoBackup) }
            )
            .padding(.horizontal, dimensions.screenMargin)
            .accessibilityHint("Opens automatic backup settings")
        }
    }

    fileprivate func ReleaseBanner(_ version: String) -> some View {
        Banner(
            "Version \(version) has been released",
            message: "See what's new in the changelog",
            systemImage: "sparkles",
            tone: .success,
            action: {
                announcing = nil
                path.append(Route.changelog)
            }
        )
        .padding(.horizontal, dimensions.screenMargin)
        .accessibilityHint("Opens the changelog")
    }

    fileprivate func SourceUpdatesBanner(_ count: Int) -> some View {
        Banner(
            "Updates ready for ^[\(count) source](inflect: true)",
            message: "Install them from the Sources tab",
            systemImage: "arrow.down.circle",
            tone: .brand,
            action: { router.tab = .sources }
        )
        .padding(.horizontal, dimensions.screenMargin)
        .accessibilityHint("Opens the Sources tab")
    }

    fileprivate func FrozenBanner(_ count: Int) -> some View {
        Banner(
            "^[\(count) collection](inflect: true) stopped updating",
            message: count == 1
                ? "Its filters point at something you no longer have"
                : "Their filters point at something you no longer have",
            systemImage: "line.3.horizontal.decrease",
            action: { path.append(Route.frozenCollections) }
        )
        .padding(.horizontal, dimensions.screenMargin)
        .accessibilityHint("Opens the list of collections needing attention")
    }

    fileprivate func PanelsSection(_ panels: PanelBookmarksViewModel) -> some View {
        let recent = Array(panels.bookmarks.prefix(Layout.panelLimit))

        return VStack(alignment: .leading, spacing: dimensions.spacing.space16) {
            SectionHeader(title: "Saved Panels") {
                Button("See All") { path.append(Route.panels) }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(minHeight: dimensions.touchTarget)
                    .buttonStyle(.plain)
            }
            .padding(.horizontal, dimensions.screenMargin)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: dimensions.spacing.space12) {
                    ForEach(recent, id: \.id) { bookmark in
                        PanelCard(bookmark, cover: panels.cover(for: bookmark))
                            .containerRelativeFrame(
                                .horizontal,
                                count: Layout.panelColumns,
                                span: 1,
                                spacing: dimensions.spacing.space12
                            )
                            .contentShape(.rect)
                            .tappable {
                                if let id = bookmark.id { path.append(Route.panel(id)) }
                            }
                            .contextMenu {
                                Button("Delete", systemImage: "trash", role: .destructive) {
                                    deletingPanel = bookmark
                                }
                            }
                            .accessibilityIdentifier("home.panel")
                    }
                }
                .scrollTargetLayout()
            }
            .padding(.horizontal, dimensions.screenMargin)
            .scrollTargetBehavior(.viewAligned)
        }
    }

    fileprivate func PanelCard(_ bookmark: PanelBookmarkRecord, cover: URL?) -> some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
            Color.clear
                .aspectRatio(Layout.panelAspect, contentMode: .fit)
                .overlay {
                    if let cover {
                        KFImage(cover)
                            .loadDiskFileSynchronously(false)
                            .backgroundDecode()
                            .resizable()
                            .placeholder { Panel.shimmer() }
                            .fade(duration: 0.25)
                            .scaledToFill()
                    } else {
                        Panel
                    }
                }
                .clipShape(.rect(cornerRadius: dimensions.radius.radius12))

            VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                Text(bookmark.seriesTitle)
                    .font(.caption)
                    .fontWeight(.medium)
                    .lineLimit(1)

                Text(noteOrChapter(bookmark))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    fileprivate nonisolated func noteOrChapter(_ bookmark: PanelBookmarkRecord) -> String {
        if let note = bookmark.note, !note.trimmingCharacters(in: .whitespaces).isEmpty {
            return note
        }
        return ReadingFormat.chapter(bookmark.chapterNumber)
    }

    fileprivate var Panel: some View {
        Rectangle()
            .fill(.primary.opacity(Layout.emptyFillOpacity))
    }

    fileprivate var addedSlot: CGSize {
        guard addedWidth > 0 else { return .zero }
        let columns = CGFloat(Layout.addedColumns)

        return AddedCard.slot(width: (addedWidth - dimensions.spacing.space12 * (columns - 1)) / columns)
    }

    fileprivate func AddedSection(entries: [HomeViewModel.AddedEntry]) -> some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space16) {
            SectionHeader(title: "Recently Added") {
                let pages = entries.count - Layout.addedColumns + 1
                if pages > 1 {
                    let leading = addedPosition.viewID(type: SeriesRecord.ID.self)
                    PageIndicator(
                        count: pages,
                        current: min(entries.firstIndex { $0.id == leading } ?? 0, pages - 1),
                        visible: Layout.addedPages)
                }
            }
            .padding(.horizontal, dimensions.screenMargin)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: dimensions.spacing.space12) {
                    ForEach(entries) { entry in
                        NavigationLink {
                            DetailsScreen(entry: .library(entry.id))
                                .navigationTransition(
                                    .zoom(sourceID: "added-\(entry.id)", in: zoom))
                        } label: {
                            AddedCard(
                                title: entry.title,
                                cover: entry.cover,
                                sourceID: entry.sourceId,
                                unreadCount: entry.unreadCount,
                                addedDate: entry.addedDate,
                                slot: addedSlot,
                                zoom: ZoomSource(id: "added-\(entry.id)", namespace: zoom)
                            )
                            .containerRelativeFrame(
                                .horizontal,
                                count: Layout.addedColumns,
                                span: 1,
                                spacing: dimensions.spacing.space12
                            )
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .simultaneousGesture(TapGesture().onEnded { detailsOpens += 1 })
                    }
                }
                .scrollTargetLayout()
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width.rounded() } action: { addedWidth = $0 }
            .padding(.horizontal, dimensions.screenMargin)
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition($addedPosition)
        }
    }

}

// MARK: - States

extension HomeScreen {
    fileprivate var Empty: some View {
        UnavailableView("No Series Yet", systemImage: "book.closed") {
            Text("Series you read and add to your library will appear here.")
        } actions: {
            Button("Browse Sources") { router.tab = .sources }
                .buttonStyle(.glassProminent)
        }
    }

    fileprivate func Unavailable(_ failure: Failure) -> some View {
        UnavailableView(failure.title, systemImage: "exclamationmark.triangle") {
            Text(failure.message)
        } actions: {
            if failure.isRetryable {
                Button("Try Again") { vm?.retry() }
                    .buttonStyle(.glassProminent)
            }
        }
    }

    fileprivate var Skeleton: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: dimensions.spacing.space20) {
                HeroSkeleton
                    .padding(.bottom, -Layout.heroOverlap)

                VStack(alignment: .leading, spacing: dimensions.spacing.space16) {
                    SectionHeader("New Chapters")

                    VStack(spacing: dimensions.spacing.space16) {
                        ForEach(0..<Layout.skeletonUpdates, id: \.self) { _ in
                            UpdateCard(
                                title: Layout.skeletonTitle, cover: nil, count: 1, latest: .now,
                                authors: Layout.skeletonAuthor)
                        }
                    }
                    .redacted(reason: .placeholder)
                }
                .padding(.horizontal, dimensions.screenMargin)
            }
            .padding(.bottom, dimensions.spacing.space16)
        }
        .scrollDisabled(true)
        .shimmer()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .ignoresSafeArea(.container, edges: .top)
        .scrollEdgeEffectHidden(true, for: .top)
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
    }

    fileprivate var HeroSkeleton: some View {
        LinearGradient(
            colors: [.primary.opacity(Layout.skeletonFillOpacity), .clear],
            startPoint: .top,
            endPoint: .bottom
        )
        .frame(height: HeroCard.panelHeight)
        .overlay(alignment: .bottom) {
            VStack(alignment: .leading, spacing: dimensions.spacing.space16) {
                VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                    Text(verbatim: Layout.skeletonTitle)
                        .font(.title.bold())
                    Text(verbatim: Layout.skeletonAuthor)
                        .font(.body)

                    HStack(spacing: dimensions.spacing.space12) {
                        Text(verbatim: Layout.skeletonFacts)
                            .font(.footnote)
                        Spacer(minLength: 0)
                        HStack(spacing: dimensions.spacing.space8) {
                            ForEach(Tracker.allCases) { _ in
                                SkeletonFill(.rect(cornerRadius: dimensions.radius.radius4))
                                    .frame(width: HeroCard.trackerSize, height: HeroCard.trackerSize)
                            }
                        }
                    }
                }
                .redacted(reason: .placeholder)

                HStack {
                    SkeletonFill(.capsule)
                        .frame(width: HeroCard.pillMinWidth, height: dimensions.size.control)
                    Spacer(minLength: 0)
                    SkeletonFill(.circle)
                        .frame(width: dimensions.size.control, height: dimensions.size.control)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.bottom, HeroCard.footerHeight)
        }
    }

    fileprivate func SkeletonFill(_ shape: some Shape) -> some View {
        shape.fill(.primary.opacity(Layout.skeletonFillOpacity))
    }
}
