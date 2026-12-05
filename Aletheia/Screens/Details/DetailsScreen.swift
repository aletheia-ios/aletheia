//
//  DetailsScreen.swift
//  Aletheia
//
//  Created by Angelo Carasig on 6/8/2026.
//

import SwiftUI
import Tagged

struct DetailsScreen: View {
    let entry: SeriesEntry

    @Environment(\.database) private var database
    @Environment(\.dimensions) private var dimensions
    @Environment(\.compositor) private var compositor
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var composer: DetailsComposer?
    @State private var reading: DetailsComposer.Chapters.Target?
    @State private var showingCovers = false
    @State private var showingSourceOrder = false
    @State private var showingScanlatorOrder = false
    @State private var showingLanguageOrder = false
    @State private var showingTitles = false
    @State private var sheetOpens = 0
    @State private var searchingAll: GlobalSearch?
    @State private var pendingSearch: GlobalSearch?
    @State private var showingEdit = false
    @State private var showingMerge = false
    @State private var creatingCollection = false
    @State private var showingSetup = false
    @State private var removing: DetailsComposer.Sources.Origin?
    @State private var splitting: DetailsComposer.Sources.Origin?
    @State private var linking: Tracker?
    @State private var managing: DetailsComposer.Tracking.Link?
    @State private var showingTracking = false
    @State private var showingRecommendations = false
    @State private var showingPanels = false
    @State private var showingHistory = false
    @State private var showingInsights = false
    @State private var marking: DetailsComposer.Chapters.Request?
    @State private var markCommitted: UUID?
    @State private var showingDisambiguation = false
    @State private var showingResetConfirmation = false
    @State private var downloadingUnread: Int?
    @State private var downloadingAll: Int?
    @State private var deletingDownloads: Int?
    @State private var nothingToDelete: String?
    @State private var deletingRead: Int?
    @State private var scroll = DetailsScroll()

    private enum Layout {
        static let sourceIcon: CGFloat = 72
        static let badgeOffset: CGFloat = 8
    }

    private var phase: LoadPhase {
        if composer?.ready == true {
            .content
        } else if composer?.failure != nil {
            .failed
        } else {
            .pending
        }
    }

    private var pillTransition: AnyTransition {
        reduceMotion ? .opacity : .move(edge: .trailing).combined(with: .opacity)
    }

    var body: some View {
        let actionFailure = composer?.actionFailure

        ZStack(alignment: .bottom) {
            Palette.canvas
                .ignoresSafeArea()

            switch phase {
            case .content:
                if let composer {
                    Loaded(composer)
                        .transition(.opacity)
                }
            case .failed:
                if let composer, let failure = composer.failure {
                    Unavailable(failure, on: composer.opener)
                        .transition(.opacity)
                }
            default:
                DetailsSkeleton()
                    .transition(.opacity)
            }
        }
        .animation(.settle, value: phase)
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $reading) { target in
            ReaderScreen(
                seriesId: target.seriesId,
                chapterId: target.chapterId
            )
        }
        .navigationDestination(item: $searchingAll) { search in
            SeriesSearchScreen(query: search.text)
        }
        .navigationDestination(item: $splitting) { origin in
            if let composer {
                DetailsSplit(
                    origin: origin,
                    series: composer.series.title,
                    cover: composer.series.cover,
                    referer: composer.series.referer,
                    sourceSlug: composer.series.sourceSlug,
                    onPrepare: { try await composer.prepareSplit(origin.id) },
                    onSplit: { split in
                        try await composer.split(split)
                        splitting = nil
                    }
                )
            }
        }
        .sheet(isPresented: $showingTracking) {
            NavigationStack {
                TrackingScreen()
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .sheet(
            isPresented: $showingRecommendations,
            onDismiss: { composer?.recommendations.retry() }
        ) {
            NavigationStack {
                RecommendationsScreen()
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button(role: .close) { showingRecommendations = false }
                        }
                    }
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .fullScreenCover(isPresented: $showingPanels) {
            if let id = composer?.seriesId {
                NavigationStack {
                    PanelBookmarksScreen(seriesId: id)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button(role: .close) { showingPanels = false }
                            }
                        }
                }
            }
        }
        .fullScreenCover(isPresented: $showingHistory) {
            if let composer, let id = composer.seriesId {
                NavigationStack {
                    ReadHistoryScreen(
                        seriesId: id,
                        seriesTitle: composer.series.title,
                        readCount: composer.series.readCount,
                        totalCount: composer.series.totalCount
                    )
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(role: .close) { showingHistory = false }
                        }
                    }
                }
            }
        }
        .fullScreenCover(isPresented: $showingInsights) {
            if let composer, let id = composer.seriesId {
                NavigationStack {
                    InsightsScreen(series: composer.series, seriesId: id)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button(role: .close) { showingInsights = false }
                            }
                        }
                }
            }
        }
        .sheet(item: $linking) { tracker in
            if let composer {
                TrackerLink(tracker, composer, onFinish: { linking = nil })
            }
        }
        .sheet(item: $managing) { link in
            if let composer {
                TrackerManage(link, composer, onFinish: { managing = nil })
            }
        }
        .modifier(DisambiguationSheet(isPresented: $showingDisambiguation, composer: composer))
        .onChange(of: composer?.identity.isAmbiguous ?? false) { _, needs in
            showingDisambiguation = needs
        }
        .alert(
            "Remove \(removing?.name ?? "this source")?",
            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } })
        ) {
            Button("Remove Source", role: .destructive) {
                guard let id = removing?.id else { return }
                removing = nil
                Task { await composer?.sources.remove(id) }
            }
            Button("Cancel", role: .cancel) { removing = nil }
        } message: {
            Text(
                "Removes its chapters too. Progress from other sources stays."
            )
        }
        .alert(
            "Reset Series?",
            isPresented: $showingResetConfirmation
        ) {
            Button("Reset Series", role: .destructive) {
                Task { await composer?.resetSeries() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(
                "Wipes progress, downloads, reading status and tracker links for this series and takes it out of your library and collections. Then it's re-fetched from the primary source only. This can't be undone."
            )
        }
        .alert(
            markTitle,
            isPresented: Binding(get: { marking != nil }, set: { if !$0 { marking = nil } })
        ) {
            if let request = marking {
                if request.read {
                    Button("Mark as Read", role: .destructive) { commit(request) }
                } else {
                    Button("Mark as Unread", role: .destructive) { commit(request) }
                }
            }
            Button("Cancel", role: .cancel) { marking = nil }
        } message: {
            if let request = marking, request.affected > 0 {
                Text(
                    request.read
                        ? "\(request.affected) \(request.affected == 1 ? "chapter" : "chapters") you're partway through will be marked as read, losing your page position."
                        : "This clears your reading progress on \(request.affected) of them. This can't be undone."
                )
            }
        }
        .sensoryFeedback(.impact(weight: .heavy), trigger: markCommitted)
        .sensoryFeedback(.impact(weight: .light), trigger: sheetOpens)
        .alert(
            downloadUnreadTitle,
            isPresented: Binding(
                get: { downloadingUnread != nil }, set: { if !$0 { downloadingUnread = nil } })
        ) {
            Button("Download Unread") {
                downloadingUnread = nil
                guard let id = composer?.seriesId else { return }
                compositor.downloads.enqueue(unreadFor: id)
            }
            Button("Cancel", role: .cancel) { downloadingUnread = nil }
        }
        .alert(
            downloadAllTitle,
            isPresented: Binding(
                get: { downloadingAll != nil }, set: { if !$0 { downloadingAll = nil } })
        ) {
            Button("Download All") {
                downloadingAll = nil
                guard let id = composer?.seriesId else { return }
                compositor.downloads.enqueue(allFor: id)
            }
            Button("Cancel", role: .cancel) { downloadingAll = nil }
        }
        .alert(
            deleteDownloadsTitle,
            isPresented: Binding(
                get: { deletingDownloads != nil }, set: { if !$0 { deletingDownloads = nil } })
        ) {
            Button("Delete All", role: .destructive) {
                deletingDownloads = nil
                guard let id = composer?.seriesId else { return }
                compositor.downloads.delete(for: id)
            }
            Button("Cancel", role: .cancel) { deletingDownloads = nil }
        } message: {
            Text("This can't be undone.")
        }
        .alert(
            deleteReadTitle,
            isPresented: Binding(
                get: { deletingRead != nil }, set: { if !$0 { deletingRead = nil } })
        ) {
            Button("Delete Read", role: .destructive) {
                deletingRead = nil
                guard let composer else { return }
                compositor.downloads.delete(chapters: composer.chapters.readDownloads)
            }
            Button("Cancel", role: .cancel) { deletingRead = nil }
        } message: {
            Text("Chapters you haven't finished stay downloaded. This can't be undone.")
        }
        .alert(
            "Nothing to Delete",
            isPresented: Binding(
                get: { nothingToDelete != nil }, set: { if !$0 { nothingToDelete = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(nothingToDelete ?? "")
        }
        .alert(
            actionFailure?.title ?? "",
            isPresented: Binding(
                get: { actionFailure != nil },
                set: { if !$0 { composer?.dismissActionFailure() } }),
            presenting: actionFailure
        ) { _ in
            Button("OK", role: .cancel) {}
        } message: { failure in
            Text(failure.message)
        }
        .sheet(isPresented: $creatingCollection) {
            if let composer {
                let library = composer.library

                CollectionForm(isSaving: library.saving) { draft in
                    Task { await library.create(collection: draft, joining: true) }
                }
            }
        }
        .sheet(isPresented: $showingSetup) {
            if let composer {
                let library = composer.library
                let tracking = composer.tracking

                DetailsSetup(
                    title: composer.series.title,
                    status: library.status,
                    collections: library.collections,
                    isSaving: library.saving,
                    accounts: tracking.accounts,
                    links: tracking.links,
                    localProgress: tracking.furthest,
                    needingSignIn: tracking.needingSignIn,
                    syncing: tracking.syncing,
                    matches: tracking.matches,
                    writing: tracking.writing,
                    onPrefetch: {
                        tracking.prefetch(adult: composer.series.classification == .Explicit)
                    },
                    onAutoLink: { tracker, candidate in
                        Task { await tracking.autoLink(tracker, candidate: candidate) }
                    },
                    onSetStatus: { status in Task { await library.set(status: status) } },
                    onToggleCollection: { id in Task { await library.toggle(collection: id) } },
                    onCreateCollection: { draft in
                        Task { await library.create(collection: draft, joining: true) }
                    },
                    linkSheet: { tracker, opening, close in
                        if opening,
                            let link = tracking.links.first(where: { $0.tracker == tracker })
                        {
                            TrackerManage(link, composer, reconciles: false, onFinish: close)
                        } else {
                            TrackerLink(tracker, composer, reconciles: false, onFinish: close)
                        }
                    }
                )
            }
        }
        .sheet(isPresented: $showingMerge) {
            if let composer {
                let series = composer.series

                DetailsMerge(
                    source: .init(
                        title: series.title,
                        authors: series.authors.joined(separator: ", "),
                        synopsis: series.synopsis.map { String($0.characters) },
                        cover: series.cover,
                        referer: series.referer,
                        sourceSlug: series.sourceSlug,
                        status: composer.library.status,
                        publication: series.publication,
                        origins: composer.sources.origins.count,
                        read: series.readCount,
                        total: series.totalCount
                    ),
                    candidates: composer.identity.matches,
                    isLoading: composer.identity.isSearching,
                    onSearch: { query in
                        guard let id = composer.seriesId else { return }
                        await composer.identity.search(query, for: id)
                    },
                    onMerge: { id in
                        showingMerge = false
                        Task { await composer.merge(into: id) }
                    }
                )
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
            }
        }
        .sheet(isPresented: $showingEdit) {
            if let composer {
                let series = composer.series

                Busy(saving: series.saving) { busy in
                    DetailsEdit(
                        titles: series.titles,
                        synopses: series.synopses,
                        metadata: series.choices,
                        isSaving: busy,
                        onSetTitle: { id in Task { await series.prefer(title: id) } },
                        onSetSynopsis: { id in Task { await series.prefer(synopsis: id) } },
                        onSetClassification: { id in
                            Task { await series.prefer(classification: id) }
                        },
                        onSetPublication: { id in Task { await series.prefer(publication: id) } }
                    )
                }
            }
        }
        .sheet(
            isPresented: $showingTitles,
            onDismiss: {
                searchingAll = pendingSearch
                pendingSearch = nil
            }
        ) {
            if let composer {
                let series = composer.series

                Busy(saving: series.saving) { busy in
                    DetailsTitles(
                        titles: series.titles,
                        isSaving: busy,
                        canRefresh: composer.refresh.canRefreshMetadata,
                        onSetPreferred: { id in Task { await series.prefer(title: id) } },
                        onSearch: { text in pendingSearch = GlobalSearch(text) },
                        onRecase: { id, value in
                            Task { await series.recase(title: id, to: value) }
                        },
                        onRefresh: { Task { await composer.refreshMetadata() } }
                    )
                }
            }
        }
        .sheet(isPresented: $showingSourceOrder) {
            if let composer {
                OriginOrder(
                    origins: composer.sources.origins,
                    onCommit: { ids in Task { await composer.sources.reorder(ids) } }
                )
            }
        }
        .sheet(isPresented: $showingScanlatorOrder) {
            if let composer {
                let sources = composer.sources

                ScanlatorOrder(
                    groups: sources.scanlatorOrder,
                    isLoading: sources.isLoadingScanlators,
                    onCommit: { origin, ids in
                        Task { await sources.reorder(scanlators: ids, in: origin) }
                    }
                )
                .task { await sources.scanlators() }
            }
        }
        .sheet(isPresented: $showingLanguageOrder) {
            if let composer {
                let sources = composer.sources

                LanguageOrder(
                    languages: sources.languageOrder,
                    isLoading: sources.isLoadingLanguages,
                    onCommit: { codes in Task { await sources.reorder(languages: codes) } }
                )
                .task { await sources.languages() }
            }
        }
        .sheet(isPresented: $showingCovers) {
            if let composer {
                let series = composer.series

                Busy(saving: series.saving) { busy in
                    DetailsCovers(
                        covers: series.covers,
                        isSaving: busy,
                        canRefresh: composer.refresh.canRefreshMetadata,
                        onSetPreferred: { id in Task { await series.prefer(cover: id) } },
                        onRefresh: { Task { await composer.refreshMetadata() } }
                    )
                }
            }
        }
        .endsInterval(.detailsOpen, when: phase != .pending)
        .task {
            guard composer == nil else { return }

            Signposts.begin(.detailsOpen)
            let composer = DetailsComposer(
                entry: entry,
                registry: compositor.registry,
                assets: compositor.assets,
                refresher: compositor.refresh,
                trackers: compositor.trackers,
                recommendations: compositor.recommendations.service,
                database: database
            )
            self.composer = composer
            await composer.load()
        }
    }

    @ViewBuilder
    private func TrackerLink(
        _ tracker: Tracker,
        _ composer: DetailsComposer,
        reconciles: Bool = true,
        onFinish: @escaping () -> Void
    ) -> some View {
        let tracking = composer.tracking
        let adult = composer.series.classification == .Explicit

        DetailsTrackerLink(
            tracker: tracker,
            seriesTitle: composer.series.title,
            existing: tracking.links.first { $0.tracker == tracker },
            adult: adult,
            localProgress: tracking.furthest,
            scoreFormat: tracking.format(for: tracker),
            onSearch: { query in
                try await tracking.search(tracker, query: query, adult: adult)
            },
            onPrefetched: { await tracking.prefetched(tracker) },
            onLoadEntry: { id in try await tracking.entry(tracker, remoteId: id) },
            onCatchUp: { progress in Task { await composer.catchUp(to: progress) } },
            onPushLocal: { Task { await tracking.push() } },
            onConflicts: { await tracking.conflicts(tracker) },
            onResolve: { text in await tracking.resolve(text, on: tracker) },
            onCommit: { candidate, update in
                try await tracking.link(
                    candidate,
                    on: tracker,
                    update: update,
                    status: composer.library.status
                )
            },
            onUnlink: { removeRemote in
                onFinish()
                guard let link = tracking.links.first(where: { $0.tracker == tracker }) else {
                    return
                }
                Task { await tracking.unlink(link, removeRemote: removeRemote) }
            },
            onCancel: onFinish,
            reconciles: reconciles
        )
    }

    @ViewBuilder
    private func TrackerManage(
        _ link: DetailsComposer.Tracking.Link,
        _ composer: DetailsComposer,
        reconciles: Bool = true,
        onFinish: @escaping () -> Void
    ) -> some View {
        let tracking = composer.tracking

        NavigationStack {
            DetailsTrackerCandidate(
                tracker: link.tracker,
                candidate: .init(
                    id: link.remoteId,
                    title: link.remoteTitle,
                    totalChapters: link.total
                ),
                localProgress: tracking.furthest,
                conflict: nil,
                scoreFormat: link.scoreFormat,
                linked: true,
                reconciles: reconciles,
                syncedDate: tracking.links.first { $0.id == link.id }?.syncedDate
                    ?? link.syncedDate,
                onLoad: { try await tracking.entry(link.tracker, remoteId: link.remoteId) },
                onCommit: { _, update in try await tracking.edit(link, update: update) },
                onUnlink: { removeRemote in
                    onFinish()
                    Task { await tracking.unlink(link, removeRemote: removeRemote) }
                },
                onCatchUp: { progress in Task { await composer.catchUp(to: progress) } },
                onPushLocal: { Task { await tracking.push() } },
                onClose: onFinish
            )
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    @ViewBuilder
    private func Loaded(_ composer: DetailsComposer) -> some View {
        DetailsBackdrop(
            cover: composer.series.cover, referer: composer.series.referer,
            source: composer.series.source, scroll: scroll
        )
        .transition(.opacity)

        ScrollView(.vertical, showsIndicators: false) {
            DetailsContent(composer: composer, actions: actions(composer))
        }
        .transition(.opacity)
        .onScrollGeometryChange(for: CGFloat.self) { geometry in
            let scrolled = geometry.contentOffset.y + geometry.contentInsets.top
            let ramped = min(max(scrolled, 0), DetailsBackdrop.blurDistance)
            return (ramped / DetailsBackdrop.blurStep).rounded() * DetailsBackdrop.blurStep
        } action: { _, offset in
            scroll.offset = offset
        }
        .refreshable { await composer.refresh() }
        .overlay(alignment: .bottomTrailing) {
            if composer.refresh.state != .idle {
                DetailsRefreshPill(
                    outcomes: composer.refresh.state.outcomes,
                    refresher: compositor.refresh,
                    inLibrary: composer.library.inLibrary
                )
                .transition(pillTransition)
            } else if composer.refresh.metadataState != .idle {
                DetailsMetadataRefreshPill(outcomes: composer.refresh.metadataState.outcomes)
                    .transition(pillTransition)
            } else if case let rebuilt = live(composer), !rebuilt.isEmpty {
                DetailsRefreshPill(
                    outcomes: rebuilt, refresher: compositor.refresh,
                    inLibrary: composer.library.inLibrary
                )
                .transition(pillTransition)
            }
        }
        .safeAreaInset(edge: .bottom) {
            DetailsContinue(
                count: composer.chapters.chapters.count,
                next: composer.chapters.next,
                started: composer.chapters.started
            ) { chapter in
                open(chapter, in: composer)
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.bottom, dimensions.spacing.space8)
        }
        .animation(.settle, value: composer.refresh.state)
        .animation(.settle, value: live(composer))
    }

    private func actions(_ composer: DetailsComposer) -> DetailsContent.Actions {
        DetailsContent.Actions(
            openCovers: {
                sheetOpens += 1
                showingCovers = true
            },
            openTitles: {
                sheetOpens += 1
                showingTitles = true
            },
            searchAll: { searchingAll = GlobalSearch(composer.series.title) },
            search: { searchingAll = GlobalSearch($0) },
            createCollection: { creatingCollection = true },
            openSetup: { showingSetup = $0 },
            openEdit: { showingEdit = true },
            openMerge: { showingMerge = true },
            openSourceOrder: { showingSourceOrder = true },
            openScanlatorOrder: { showingScanlatorOrder = true },
            openLanguageOrder: { showingLanguageOrder = true },
            openSplit: { splitting = $0 },
            confirmRemove: { removing = $0 },
            link: { linking = $0 },
            manage: { link in
                sheetOpens += 1
                Signposts.begin(.trackerSheetOpen)
                managing = link
            },
            connect: { showingTracking = true },
            catchUp: { progress in Task { await composer.catchUp(to: progress) } },
            mark: { read, numbers in requestMark(composer, read: read, numbers: numbers) },
            read: { chapter in open(chapter, in: composer) },
            openRecommendations: { showingRecommendations = true },
            openPanels: { showingPanels = true },
            openHistory: {
                Signposts.begin(.readHistoryOpen)
                showingHistory = true
            },
            openInsights: {
                Signposts.begin(.insightsOpen)
                showingInsights = true
            },
            confirmReset: { showingResetConfirmation = true },
            confirmDownloadUnread: { requestDownloadUnread(composer) },
            confirmDownloadAll: { requestDownloadAll(composer) },
            downloadNext: { count in
                guard let id = composer.seriesId else { return }
                compositor.downloads.enqueue(next: count, for: id)
            },
            confirmDeleteDownloads: { requestDeleteDownloads(composer) },
            confirmDeleteRead: { requestDeleteRead(composer) }
        )
    }

    private func open(_ chapter: DetailsComposer.Chapters.Row, in composer: DetailsComposer) {
        guard let target = composer.chapters.read(chapter) else { return }
        Task { await composer.chapters.open(chapter) }
        reading = target
    }

    private func live(_ composer: DetailsComposer) -> [DetailsComposer.Refresh.Outcome] {
        let refresh = compositor.refresh
        let waiting =
            composer.seriesId.map {
                refresh.isQueued(series: $0.rawValue) || refresh.isChecking(series: $0.rawValue)
            } ?? false

        return composer.refresh.origins.compactMap { target in
            guard refresh.isChecking(origin: target.id) || waiting else { return nil }
            return .init(id: target.id, name: target.name, icon: target.icon, result: nil)
        }
    }

    @ViewBuilder
    private func Unavailable(_ failure: Failure, on source: Source?) -> some View {
        UnavailableView(title: Text(failure.title)) {
            if let source {
                SourceIcon(
                    source.descriptor.icon, size: Layout.sourceIcon,
                    cornerRadius: dimensions.radius.radius16
                )
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "exclamationmark.circle.fill")
                        .font(.title2)
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.black, .warning)
                        .background(.canvas, in: .circle)
                        .offset(x: Layout.badgeOffset, y: Layout.badgeOffset)
                }
            } else {
                Image(
                    systemName: failure.isRetryable
                        ? "exclamationmark.triangle" : "questionmark.circle"
                )
            }
        } description: {
            VStack(spacing: dimensions.spacing.space8) {
                Text(failure.message)

                if let source, let stub = composer?.stub {
                    Text("\(stub.title) · \(source.descriptor.name)")
                        .font(.footnote)
                        .foregroundStyle(.muted)
                }
            }
        } actions: {
            VStack(spacing: dimensions.spacing.space12) {
                if failure.isRetryable {
                    Button {
                        Task { await composer?.retry() }
                    } label: {
                        Label("Try Again", systemImage: "arrow.clockwise")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(.brand)
                }

                if let source, !failure.isOffline {
                    Link(destination: source.descriptor.baseURL) {
                        Label {
                            Text("Open Series in Browser")
                        } icon: {
                            SourceIcon(
                                source.descriptor.icon, size: dimensions.size.icon20,
                                cornerRadius: dimensions.radius.radius4)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glass)
                }
            }
            .controlSize(.large)
            .padding(.horizontal, dimensions.spacing.space32)
        }
    }

    private var markTitle: String {
        let count = marking?.scope ?? 0
        let noun = count == 1 ? "Chapter" : "Chapters"
        if marking?.read == true {
            return "Mark \(count) \(noun) as Read?"
        } else {
            return "Mark \(count) \(noun) as Unread?"
        }
    }

    private func requestMark(_ composer: DetailsComposer, read: Bool, numbers: [Double]) {
        if let request = composer.chapters.request(read: read, numbers: numbers) {
            marking = request
        } else {
            Task { await composer.chapters.mark(read: read, numbers: numbers) }
        }
    }

    private func commit(_ request: DetailsComposer.Chapters.Request) {
        marking = nil
        markCommitted = request.id
        Task { await composer?.chapters.mark(read: request.read, numbers: request.numbers) }
    }

    private var downloadUnreadTitle: String {
        let count = downloadingUnread ?? 0
        return "Download \(count) Unread \(count == 1 ? "Chapter" : "Chapters")?"
    }

    private var downloadAllTitle: String {
        let count = downloadingAll ?? 0
        return "Download \(count) \(count == 1 ? "Chapter" : "Chapters")?"
    }

    private var deleteDownloadsTitle: String {
        let count = deletingDownloads ?? 0
        return "Delete \(count) Downloaded \(count == 1 ? "Chapter" : "Chapters")?"
    }

    private var deleteReadTitle: String {
        let count = deletingRead ?? 0
        return "Delete \(count) Read \(count == 1 ? "Chapter" : "Chapters")?"
    }

    private func requestDownloadUnread(_ composer: DetailsComposer) {
        let count = composer.chapters.unreadToDownload
        guard count > 0 else { return }
        downloadingUnread = count
    }

    private func requestDownloadAll(_ composer: DetailsComposer) {
        let count = composer.chapters.toDownload
        guard count > 0 else { return }
        downloadingAll = count
    }

    private func requestDeleteDownloads(_ composer: DetailsComposer) {
        let count = composer.chapters.downloadedCount
        guard count > 0 else {
            nothingToDelete = "No chapters are downloaded for this series."
            return
        }
        deletingDownloads = count
    }

    private func requestDeleteRead(_ composer: DetailsComposer) {
        let count = composer.chapters.readDownloads.count
        guard count > 0 else {
            nothingToDelete = "No read chapters are downloaded for this series."
            return
        }
        deletingRead = count
    }
}

private struct DisambiguationSheet: ViewModifier {
    @Binding var isPresented: Bool
    let composer: DetailsComposer?

    @Environment(\.dismiss) private var dismiss

    func body(content: Content) -> some View {
        content.sheet(isPresented: $isPresented) {
            if let composer {
                DetailsDisambiguation(
                    candidates: composer.identity.candidates,
                    onAttach: { id in
                        isPresented = false
                        Task { await composer.attach(to: id) }
                    },
                    onKeepSeparate: {
                        isPresented = false
                        Task { await composer.separate() }
                    },
                    onCancel: {
                        isPresented = false
                        composer.cancel()
                        dismiss()
                    }
                )
                .interactiveDismissDisabled()
            }
        }
    }
}
