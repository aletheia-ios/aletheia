//
//  HomeScreen.swift
//  aletheia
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

    @AppStorage(Preferences.Key.bypassAdultSources) private var bypassAdult = Preferences.Default
        .bypassAdultSources

    @State private var vm: HomeViewModel?
    @State private var path = NavigationPath()
    @State private var reading: ReadingTarget?
    @State private var showingUpdates = false
    @State private var showingFailures = false
    @State private var showingFrozenCollections = false
    @State private var showingAutoBackup = false
    @State private var showingSettings = false
    @State private var panels: PanelBookmarksViewModel?
    @State private var panelRoute: PanelBookmarkRecord.ID?

    init(vm: HomeViewModel? = nil) {
        _vm = State(initialValue: vm)
    }

    private struct ReadingTarget: Identifiable, Hashable {
        let seriesId: SeriesRecord.ID
        let chapterId: ChapterRecord.ID
        var id: ChapterRecord.ID { chapterId }
    }

    private enum Layout {
        static let addedColumns = 3
        static let panelColumns = 3
        static let panelLimit = 8
        static let panelAspect: CGFloat = 11 / 16
        static let skeletonUpdates = 3
        static let skeletonDots: CGFloat = 44
        static let skeletonDot: CGFloat = 6
        static let skeletonDotsRow: CGFloat = 32
        static let contentOffset: CGFloat = -20
        static let emptyFillOpacity = 0.05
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
            .wallpaper()
            .navigationTitle("Home")
            .navigationSubtitle(Constants.App.versionLabel ?? "")
            .toolbarTitleDisplayMode(.inlineLarge)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Image(systemName: "person.crop.circle")
                        .tappable { showingSettings = true }
                        .accessibilityLabel("Settings")
                }
            }
            .navigationDestination(for: SeriesEntry.self) { DetailsScreen(entry: $0) }
            .navigationDestination(item: $reading) { target in
                ReaderScreen(seriesId: target.seriesId, chapterId: target.chapterId)
            }
            .navigationDestination(isPresented: $showingUpdates) {
                UpdatesScreen()
            }
            .navigationDestination(isPresented: $showingFailures) {
                FailuresScreen()
            }
            .navigationDestination(isPresented: $showingFrozenCollections) {
                CollectionFailuresScreen()
            }
            .navigationDestination(isPresented: $showingAutoBackup) {
                AutoBackupScreen()
            }
            .navigationDestination(isPresented: $showingSettings) {
                SettingsScreen()
            }
            .navigationDestination(item: $panelRoute) { id in
                if let panels, let bookmark = panels.bookmarks.first(where: { $0.id == id }) {
                    PanelBookmarkDetailScreen(bookmark: bookmark, vm: panels)
                }
            }
            .task {
                guard vm == nil else { return }
                let model = HomeViewModel(
                    database: compositor.database,
                    assets: compositor.assets,
                    registry: compositor.registry
                )
                vm = model
                model.observe()
            }
            .task {
                guard panels == nil else { return }
                let model = PanelBookmarksViewModel(
                    database: compositor.database, assets: compositor.assets)
                panels = model
                model.observe()
            }
            .onAppear { vm?.observe() }
            .onDisappear { vm?.pause() }
            .onChange(of: bypassAdult) { vm?.retry() }
        }
    }
}

// MARK: - Content

extension HomeScreen {
    fileprivate func Content(_ vm: HomeViewModel) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: dimensions.spacing.space24) {
                let continueReading = vm.continueReading
                if !continueReading.isEmpty {
                    HeroCarousel(
                        entries: continueReading,
                        onContinue: { entry in
                            reading = ReadingTarget(
                                seriesId: entry.id, chapterId: entry.target.chapterId)
                        },
                        onDetails: { entry in
                            path.append(SeriesEntry.library(entry.id))
                        }
                    )
                }

                Group {
                    let failing = vm.failingSources
                    if failing > 0 {
                        FailingBanner(failing)
                    }

                    let unsynced = vm.failingTrackers + compositor.trackers.strandedSeries
                    if unsynced > 0 {
                        StalledBanner(unsynced)
                    }

                    let frozen = compositor.rules.count
                    if frozen > 0 {
                        FrozenBanner(frozen)
                    }

                    BackupBanner

                    let added = vm.recentlyAdded
                    let settled = !added.isEmpty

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
                .offset(y: hasHero ? Layout.contentOffset : 0)
            }
            .padding(.bottom, dimensions.spacing.space16)
            .padding(.top, hasHero ? 0 : dimensions.spacing.space16)
        }
        .scrollIndicators(.hidden)
        .ignoresSafeArea(.container, edges: hasHero ? .top : [])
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
        VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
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
        VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
            SectionHeader("New Chapters")

            GlassEffectContainer(spacing: dimensions.spacing.space12) {
                VStack(spacing: dimensions.spacing.space12) {
                    ForEach(updates) { entry in
                        UpdateCard(
                            title: entry.title,
                            cover: entry.cover,
                            count: entry.count,
                            latest: entry.latest
                        )
                        .contentShape(.rect)
                        .tappable {
                            path.append(SeriesEntry.library(entry.id))
                        }
                        .contextMenu {
                            Button {
                                reading = ReadingTarget(
                                    seriesId: entry.id, chapterId: entry.target.chapterId)
                            } label: {
                                Label(
                                    "Read \(ReadingFormat.chapter(entry.target.number))",
                                    systemImage: "book.pages")
                            }
                        }
                    }
                }
            }

            Banner(
                "View All Updates",
                message: "Everything with new chapters",
                systemImage: "clock.arrow.trianglehead.counterclockwise.rotate.90",
                tone: .brand,
                action: { showingUpdates = true }
            )
            .accessibilityHint("Opens the updates screen")
        }
        .padding(.horizontal, dimensions.screenMargin)
    }

    fileprivate func FailingBanner(_ count: Int) -> some View {
        Banner(
            "^[\(count) source](inflect: true) couldn't update",
            message: "Their series aren't getting new chapters",
            systemImage: "exclamationmark.triangle.fill",
            action: { showingFailures = true }
        )
        .padding(.horizontal, dimensions.screenMargin)
        .accessibilityHint("Opens the list of sources needing attention")
    }

    fileprivate func StalledBanner(_ count: Int) -> some View {
        Banner(
            "^[\(count) series isn't syncing](inflect: true)",
            message: "Your progress hasn't reached the tracker yet",
            systemImage: "app.connected.to.app.below.fill",
            action: { showingFailures = true }
        )
        .padding(.horizontal, dimensions.screenMargin)
        .accessibilityHint("Opens the list of failures")
    }

    @ViewBuilder
    fileprivate var BackupBanner: some View {
        if compositor.backups.failure != nil || BackupLocation.isUnreachableNow {
            Banner(
                "Backups aren't running",
                message: "Your backup folder can't be reached",
                systemImage: "externaldrive.badge.exclamationmark",
                action: { showingAutoBackup = true }
            )
            .padding(.horizontal, dimensions.screenMargin)
            .accessibilityHint("Opens automatic backup settings")
        } else if let next = compositor.backups.nextDate {
            Banner(
                title: Text("Next backup \(next.formatted(.relative(presentation: .named)))"),
                message: Text("Saved to the backup folder"),
                systemImage: "externaldrive.badge.timemachine",
                tone: .brand,
                progress: compositor.backups.progress,
                action: { showingAutoBackup = true }
            )
            .padding(.horizontal, dimensions.screenMargin)
            .accessibilityHint("Opens automatic backup settings")
        }
    }

    fileprivate func FrozenBanner(_ count: Int) -> some View {
        Banner(
            "^[\(count) collection](inflect: true) stopped updating",
            message: "Their filters point at something you no longer have",
            systemImage: "line.3.horizontal.decrease",
            action: { showingFrozenCollections = true }
        )
        .padding(.horizontal, dimensions.screenMargin)
        .accessibilityHint("Opens the list of collections needing attention")
    }

    fileprivate func PanelsSection(_ panels: PanelBookmarksViewModel) -> some View {
        let recent = Array(panels.bookmarks.prefix(Layout.panelLimit))

        return VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
            SectionHeader(title: "Saved Panels") {
                if panels.bookmarks.count > Layout.panelLimit {
                    Text("\(panels.bookmarks.count)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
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
                            .tappable { panelRoute = bookmark.id }
                            .contextMenu {
                                Button("Delete", systemImage: "trash", role: .destructive) {
                                    Task { await panels.delete(bookmark) }
                                }
                            }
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

    fileprivate func AddedSection(entries: [HomeViewModel.AddedEntry]) -> some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
            SectionHeader("Recently Added")
                .padding(.horizontal, dimensions.screenMargin)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: dimensions.spacing.space12) {
                    ForEach(entries) { entry in
                        NavigationLink(value: SeriesEntry.library(entry.id)) {
                            AddedCard(
                                title: entry.title,
                                cover: entry.cover,
                                unreadCount: entry.unreadCount,
                                addedDate: entry.addedDate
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
                    }
                }
                .scrollTargetLayout()
            }
            .padding(.horizontal, dimensions.screenMargin)
            .scrollTargetBehavior(.viewAligned)
        }
    }

}

// MARK: - States

extension HomeScreen {
    fileprivate var Empty: some View {
        ContentUnavailableView {
            Label("No Series Yet", systemImage: "book.closed")
        } description: {
            Text("Series you read and add to your library will appear here.")
        } actions: {
            Button("Browse Sources") { router.tab = .sources }
                .buttonStyle(.glassProminent)
        }
    }

    fileprivate func Unavailable(_ failure: Failure) -> some View {
        ContentUnavailableView {
            Label(failure.title, systemImage: "exclamationmark.triangle")
        } description: {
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
            VStack(alignment: .leading, spacing: dimensions.spacing.space24) {
                VStack(spacing: 0) {
                    RoundedRectangle(cornerRadius: dimensions.radius.radius20, style: .continuous)
                        .fill(.primary.opacity(Layout.emptyFillOpacity))
                        .frame(height: HeroCard.panelHeight)
                        .padding(.vertical, dimensions.spacing.space16)

                    Capsule()
                        .fill(.primary.opacity(Layout.emptyFillOpacity))
                        .frame(width: Layout.skeletonDots, height: Layout.skeletonDot)
                        .frame(height: Layout.skeletonDotsRow)
                        .offset(y: Layout.contentOffset)
                }

                VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                    SectionHeader("New Chapters")

                    VStack(spacing: dimensions.spacing.space16) {
                        ForEach(0..<Layout.skeletonUpdates, id: \.self) { _ in
                            UpdateCard(title: "", cover: nil, count: 0, latest: .distantPast)
                        }
                    }
                }
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.vertical, dimensions.spacing.space16)
        }
        .scrollDisabled(true)
        .shimmer()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Previews

#if DEBUG
    private enum Mock {
        static let titles: [String] = [
            "A Former Hero Returned From Another World",
            "Heavenly Solo Defender",
            "The Villainess Wants a Quiet Life",
            "Solo Leveling",
            "Tower of God",
            "Nano Machine",
            "Omniscient Reader",
            "Lookism",
        ]

        static func title(_ index: Int) -> String {
            titles[index % titles.count]
        }

        static let cover = URL(
            string: "https://mangadex.org/covers"
                + "/e9d69f82-4c53-44ce-a94b-32303d172227"
                + "/6fc27968-9405-443d-9e2c-a094c06324cd.jpg.512.jpg"
        )

        static func read(_ index: Int) -> Double {
            Double(20 + index * 13)
        }

        static func target(_ index: Int) -> ContinueTarget {
            let id = ChapterRecord.ID(rawValue: Int64(index + 1))
            if index.isMultiple(of: 2) {
                return .resume(chapterId: id, number: read(index), progress: 0.45)
            } else {
                return .start(chapterId: id, number: read(index) + 1)
            }
        }

        static func continuing(_ count: Int) -> [HomeViewModel.ContinueEntry] {
            (0..<count).map { index in
                let id = SeriesRecord.ID(rawValue: Int64(index + 1))
                let lastRead: Date = .now.addingTimeInterval(TimeInterval(-index * 3_600))
                return HomeViewModel.ContinueEntry(
                    id: id,
                    title: title(index),
                    cover: cover,
                    unreadCount: index * 3,
                    lastReadDate: lastRead,
                    target: target(index),
                    adult: index.isMultiple(of: 4),
                    authors: index == 2 ? nil : "Yuna Seo, Haneul Park, Jiwoo Lim",
                    publication: [.Ongoing, .Hiatus, .Completed][index % 3],
                    totalChapters: 60 + index * 40,
                    lastReadNumber: read(index)
                )
            }
        }

        static func added(_ count: Int) -> [HomeViewModel.AddedEntry] {
            (0..<count).map { index in
                let id = SeriesRecord.ID(rawValue: Int64(100 + index))
                let unread: Int = index.isMultiple(of: 3) ? 0 : index * 7
                return HomeViewModel.AddedEntry(
                    id: id,
                    title: title(index + 3),
                    cover: nil,
                    unreadCount: unread,
                    addedDate: .now.addingTimeInterval(TimeInterval(-index * 86_400)),
                    adult: index.isMultiple(of: 4)
                )
            }
        }

        static func updates(_ count: Int) -> [HomeViewModel.UpdateEntry] {
            (0..<count).map { index in
                let id = SeriesRecord.ID(rawValue: Int64(200 + index))
                return HomeViewModel.UpdateEntry(
                    id: id,
                    title: title(index + 1),
                    cover: nil,
                    count: [3, 1, 12, 2, 7][index % 5],
                    latest: .now.addingTimeInterval(TimeInterval(-index * 5_400)),
                    target: target(index),
                    adult: index.isMultiple(of: 4)
                )
            }
        }

        static func snapshot(
            continuing count: Int = 4,
            added addedCount: Int = 8,
            updates updateCount: Int = 5,
            failing: Int = 0
        ) -> HomeViewModel.Snapshot {
            HomeViewModel.Snapshot(
                continueReading: continuing(count),
                updates: updates(updateCount),
                recentlyAdded: added(addedCount),
                failingSources: failing
            )
        }
    }

    #Preview("Content") {
        HomeScreen(vm: .preview(snapshot: Mock.snapshot()))
    }

    #Preview("Nothing Waiting") {
        HomeScreen(vm: .preview(snapshot: Mock.snapshot(updates: 0)))
    }

    #Preview("Sparse") {
        HomeScreen(vm: .preview(snapshot: Mock.snapshot(continuing: 1, added: 2, updates: 0)))
    }

    #Preview("Sources Failing") {
        HomeScreen(vm: .preview(snapshot: Mock.snapshot(failing: 3)))
    }

    #Preview("Failed") {
        HomeScreen(
            vm: .preview(
                failure: Failure(
                    title: "Couldn't Load Home",
                    message: "Something unexpected went wrong. Please try again.",
                    isRetryable: true
                )
            )
        )
    }

    #Preview("Loading") {
        HomeScreen(vm: .preview())
    }
#endif
