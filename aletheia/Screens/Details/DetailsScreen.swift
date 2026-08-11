//
//  DetailsScreen.swift
//  aletheia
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
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var vm: DetailsViewModel?
    @State private var reading: DetailsViewModel.ReaderTarget?
    @State private var showingCovers = false
    @State private var showingSourceOrder = false
    @State private var showingScanlatorOrder = false
    @State private var showingLanguageOrder = false
    @State private var showingTitles = false
    @State private var searchingAll = false
    @State private var showingEdit = false
    @State private var showingMerge = false
    @State private var showingCollections = false
    @State private var showingSetup = false
    @State private var removing: DetailsSources.Origin?
    @State private var linking: Tracker?
    @State private var managing: DetailsTracking.Link?
    @State private var showingTracking = false
    @State private var marking: DetailsViewModel.MarkRequest?
    @State private var markCommitted: UUID?
    @State private var showingDisambiguation = false
    @State private var scroll = DetailsScroll()

    private enum Layout {
        static let badgeSize: CGFloat = 20
        static let pillWidth: CGFloat = 320
    }

    private var phase: LoadPhase {
        if vm?.isReady == true { .content }
        else if vm?.failure != nil { .failed }
        else { .pending }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Palette.canvas
                .ignoresSafeArea()

            switch phase {
            case .content:
                if let vm {
                    Loaded(vm)
                        .transition(.opacity)
                }
            case .failed:
                if let vm, let failure = vm.failure {
                    Unavailable(failure)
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
        .navigationDestination(isPresented: $searchingAll) {
            SearchScreen(query: vm?.title ?? "", embedded: true)
        }
        .sheet(isPresented: $showingTracking) {
            NavigationStack {
                TrackingScreen()
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .sheet(item: $linking) { tracker in
            if let vm {
                TrackerLink(tracker, vm: vm, onFinish: { linking = nil })
            }
        }
        .sheet(item: $managing) { link in
            if let vm {
                TrackerManage(link, vm: vm, onFinish: { managing = nil })
            }
        }
        .sheet(isPresented: $showingDisambiguation) {
            if let vm {
                DetailsDisambiguation(
                    candidates: vm.candidates,
                    onAttach: { id in
                        showingDisambiguation = false
                        Task { await vm.attach(to: id) }
                    },
                    onKeepSeparate: {
                        showingDisambiguation = false
                        Task { await vm.keepSeparate() }
                    },
                    onCancel: {
                        showingDisambiguation = false
                        vm.cancel()
                        dismiss()
                    }
                )
                .interactiveDismissDisabled()
            }
        }
        .onChange(of: vm?.needsDisambiguation ?? false) { _, needs in
            showingDisambiguation = needs
        }
        .alert(
            vm?.actionFailure?.title ?? "",
            isPresented: Binding(
                get: { vm?.actionFailure != nil },
                set: { if !$0 { vm?.clearActionFailure() } }
            )
        ) {
            Button("OK", role: .cancel) { vm?.clearActionFailure() }
        } message: {
            Text(vm?.actionFailure?.message ?? "")
        }
        .confirmationDialog(
            "Remove \(removing?.name ?? "this source")?",
            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
            titleVisibility: .visible
        ) {
            Button("Remove Source", role: .destructive) {
                guard let id = removing?.id else { return }
                removing = nil
                Task { await vm?.removeOrigin(id) }
            }
            Button("Cancel", role: .cancel) { removing = nil }
        } message: {
            Text("Removes its chapters too. Progress from other sources stays.")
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
                if request.read {
                    Text("\(request.affected) \(request.affected == 1 ? "chapter" : "chapters") you're partway through will be marked finished, losing your page position.")
                } else {
                    Text("This clears your reading progress on \(request.affected) of them. This can't be undone.")
                }
            }
        }
        .sensoryFeedback(.impact(weight: .heavy), trigger: markCommitted)
        .sheet(isPresented: $showingCollections) {
            if let vm {
                CollectionPicker(
                    collections: vm.availableCollections,
                    isSaving: vm.isSaving,
                    onToggle: { id in Task { await vm.toggleCollection(id) } },
                    onCreate: { name, description in
                        Task { await vm.createCollection(name: name, description: description) }
                    }
                )
            }
        }
        .sheet(isPresented: $showingSetup) {
            if let vm {
                DetailsSetup(
                    title: vm.title,
                    status: vm.status,
                    collections: vm.availableCollections,
                    isSaving: vm.isSaving,
                    accounts: vm.trackerAccounts,
                    links: vm.links,
                    localProgress: vm.localProgress,
                    needingSignIn: vm.trackersNeedingSignIn,
                    syncing: vm.syncingTrackers,
                    onSetStatus: { status in Task { await vm.setStatus(status) } },
                    onToggleCollection: { id in Task { await vm.toggleCollection(id) } },
                    onCreateCollection: { name, description in
                        Task { await vm.createCollection(name: name, description: description) }
                    },
                    linkSheet: { tracker, close in
                        if let link = vm.links.first(where: { $0.tracker == tracker }) {
                            TrackerManage(link, vm: vm, onFinish: close)
                        } else {
                            TrackerLink(tracker, vm: vm, onFinish: close)
                        }
                    }
                )
            }
        }
        .sheet(isPresented: $showingMerge) {
            if let vm {
                DetailsMerge(
                    source: .init(
                        title: vm.title,
                        authors: vm.authors.joined(separator: ", "),
                        synopsis: vm.synopsis.map { String($0.characters) },
                        cover: vm.cover,
                        referer: vm.referer,
                        status: vm.status,
                        publication: vm.publication,
                        origins: vm.origins.count,
                        read: vm.readCount,
                        total: vm.chapters.count
                    ),
                    candidates: vm.mergeCandidates,
                    isLoading: vm.isLoadingMergeCandidates,
                    onSearch: { query in await vm.loadMergeCandidates(query: query) },
                    onMerge: { id in
                        showingMerge = false
                        Task { await vm.merge(into: id) }
                    }
                )
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
        }
        .sheet(isPresented: $showingEdit) {
            if let vm {
                DetailsEdit(
                    titles: vm.titles,
                    synopses: vm.synopses,
                    metadata: vm.metadataChoices,
                    isSaving: vm.isSaving,
                    onSetTitle: { id in Task { await vm.setPreferredTitle(id) } },
                    onSetSynopsis: { id in Task { await vm.setPreferredSynopsis(id) } },
                    onSetMetadata: { id in Task { await vm.setPreferredMetadata(id) } }
                )
            }
        }
        .sheet(isPresented: $showingTitles) {
            if let vm {
                DetailsTitles(
                    titles: vm.titles,
                    isSaving: vm.isSaving,
                    onSetPreferred: { id in Task { await vm.setPreferredTitle(id) } }
                )
            }
        }
        .sheet(isPresented: $showingSourceOrder) {
            if let vm {
                OriginOrder(
                    origins: vm.origins,
                    onCommit: { ids in Task { await vm.reorderOrigins(ids) } }
                )
            }
        }
        .sheet(isPresented: $showingScanlatorOrder) {
            if let vm {
                ScanlatorOrder(
                    groups: vm.scanlatorGroups,
                    isLoading: vm.isLoadingScanlators,
                    onCommit: { origin, ids in
                        Task { await vm.reorderScanlators(origin, ids) }
                    }
                )
                .task { await vm.loadScanlators() }
            }
        }
        .sheet(isPresented: $showingLanguageOrder) {
            if let vm {
                LanguageOrder(
                    languages: vm.languageOrder,
                    isLoading: vm.isLoadingLanguages,
                    onCommit: { codes in Task { await vm.reorderLanguages(codes) } }
                )
                .task { await vm.loadLanguages() }
            }
        }
        .sheet(isPresented: $showingCovers) {
            if let vm {
                DetailsCovers(
                    covers: vm.covers,
                    referer: vm.referer,
                    isSaving: vm.isSaving,
                    onSetPreferred: { id in Task { await vm.setPreferredCover(id) } }
                )
            }
        }
        .task {
            guard vm == nil else { return }

            let vm = DetailsViewModel(
                entry: entry,
                registry: compositor.registry,
                assets: compositor.assets,
                refresher: compositor.refresh,
                trackers: compositor.trackers,
                database: database
            )
            self.vm = vm
            await vm.load()
        }
    }

    private var sourceName: String {
        guard case .source(let slug, _) = entry else { return "" }
        return compositor.registry.source(slug: slug)?.descriptor.name ?? slug
    }

    // MARK: Tracking sheets

    @ViewBuilder
    private func TrackerLink(
        _ tracker: Tracker,
        vm: DetailsViewModel,
        onFinish: @escaping () -> Void
    ) -> some View {
        DetailsTrackerLink(
            tracker: tracker,
            seriesTitle: vm.title,
            existing: vm.links.first { $0.tracker == tracker },
            adult: vm.classification == .Explicit,
            localProgress: vm.localProgress,
            scoreFormat: vm.scoreFormat(for: tracker),
            onSearch: { query in
                try await vm.searchTrackers(query, on: tracker, adult: vm.classification == .Explicit)
            },
            onLoadEntry: { id in try await vm.trackerEntry(tracker, remoteId: id) },
            onCatchUp: { progress in Task { await vm.catchUp(to: progress) } },
            onPushLocal: { Task { await vm.pushLocalToTrackers() } },
            onConflicts: { await vm.trackerConflicts(on: tracker) },
            onResolve: { text in await vm.resolveTracker(text, on: tracker) },
            onCommit: { candidate, update in try await vm.link(candidate, on: tracker, update: update) },
            onUnlink: { removeRemote in
                onFinish()
                guard let link = vm.links.first(where: { $0.tracker == tracker }) else { return }
                Task { await vm.unlink(link, removeRemote: removeRemote) }
            },
            onCancel: onFinish
        )
    }

    @ViewBuilder
    private func TrackerManage(
        _ link: DetailsTracking.Link,
        vm: DetailsViewModel,
        onFinish: @escaping () -> Void
    ) -> some View {
        NavigationStack {
            DetailsTrackerCandidate(
                tracker: link.tracker,
                candidate: .init(
                    id: link.remoteId,
                    title: link.remoteTitle,
                    totalChapters: link.total
                ),
                localProgress: vm.localProgress,
                conflict: nil,
                scoreFormat: link.scoreFormat,
                linked: true,
                syncedDate: link.syncedDate,
                onLoad: { try await vm.trackerEntry(link.tracker, remoteId: link.remoteId) },
                onCommit: { _, update in try await vm.editTracker(link, update: update) },
                onUnlink: { removeRemote in
                    onFinish()
                    Task { await vm.unlink(link, removeRemote: removeRemote) }
                },
                onCatchUp: { progress in Task { await vm.catchUp(to: progress) } },
                onPushLocal: { Task { await vm.pushLocalToTrackers() } },
                onClose: onFinish
            )
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    @ViewBuilder
    private func Loaded(_ vm: DetailsViewModel) -> some View {
        DetailsBackdrop(cover: vm.cover, referer: vm.referer, scroll: scroll)
            .transition(.opacity)

        ScrollView(.vertical, showsIndicators: false) {
            Content(vm)
        }
        .transition(.opacity)
        .onScrollGeometryChange(for: CGFloat.self) { geometry in
            let scrolled = geometry.contentOffset.y + geometry.contentInsets.top
            let ramped = min(max(scrolled, 0), DetailsBackdrop.blurDistance)
            return (ramped / DetailsBackdrop.blurStep).rounded() * DetailsBackdrop.blurStep
        } action: { _, offset in
            scroll.offset = offset
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .refreshable { await vm.refresh() }
        .overlay(alignment: .bottomTrailing) {
            if vm.refreshState != .idle {
                Refreshing(vm.refreshState.outcomes)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            } else if case let rebuilt = live(vm), !rebuilt.isEmpty {
                Refreshing(rebuilt)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .safeAreaInset(edge: .bottom) {
            DetailsContinue(chapters: vm.chapters) { chapter in
                guard let target = vm.read(chapter) else { return }
                Task { await vm.open(chapter) }
                reading = target
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.bottom, dimensions.spacing.space8)
        }
        .animation(.settle, value: vm.refreshState)
        .animation(.settle, value: live(vm))
    }

    private func live(_ vm: DetailsViewModel) -> [DetailsViewModel.RefreshState.Outcome] {
        let refresh = compositor.refresh
        let waiting = vm.seriesId.map {
            refresh.isQueued(series: $0.rawValue) || refresh.isChecking(series: $0.rawValue)
        } ?? false

        return vm.refreshables.compactMap { target in
            guard refresh.isChecking(origin: target.originId) || waiting else { return nil }
            return .init(id: target.originId, name: target.name, icon: target.icon, result: nil)
        }
    }

    private func Refreshing(_ outcomes: [DetailsViewModel.RefreshState.Outcome]) -> some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
            ForEach(outcomes) { outcome in
                Outcome(outcome)
            }
        }
        .padding(.horizontal, dimensions.spacing.space16)
        .padding(.vertical, dimensions.spacing.space12)
        .frame(maxWidth: Layout.pillWidth, alignment: .leading)
        .glassEffect(.regular, in: .rect(cornerRadius: dimensions.radius.radius16))
        .padding(dimensions.screenMargin)
    }

    private func Outcome(_ outcome: DetailsViewModel.RefreshState.Outcome) -> some View {
        let started = compositor.refresh.isChecking(origin: outcome.id)

        return HStack(spacing: dimensions.spacing.space8) {
            Icon(outcome, started: started)

            Text(outcome.name)
                .font(.subheadline)
                .fontWeight(.medium)
                .lineLimit(1)

            Message(outcome.result, started: started)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }

    private func Icon(_ outcome: DetailsViewModel.RefreshState.Outcome, started: Bool) -> some View {
        Group {
            switch outcome.result {
            case nil where !started:
                Image(systemName: "clock")
                    .foregroundStyle(.muted)
                    .transition(reduceMotion ? .opacity : AnyTransition(.symbolEffect(.drawOn)))

            case nil:
                Image(systemName: "progress.indicator")
                    .foregroundStyle(.secondary)
                    .symbolEffect(.rotate, options: .repeat(.continuous), isActive: !reduceMotion)
                    .transition(reduceMotion ? .opacity : AnyTransition(.symbolEffect(.drawOn)))

            case .added:
                Image(systemName: "plus.circle.fill")
                    .foregroundStyle(.success)
                    .transition(reduceMotion ? .opacity : AnyTransition(.symbolEffect(.drawOn)))

            case .unchanged:
                Image(systemName: "minus.circle")
                    .foregroundStyle(.muted)
                    .transition(reduceMotion ? .opacity : AnyTransition(.symbolEffect(.drawOn)))

            case .failed:
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.warning)
                    .transition(reduceMotion ? .opacity : AnyTransition(.symbolEffect(.drawOn)))

            case .cancelled:
                Image(systemName: "xmark.circle")
                    .foregroundStyle(.muted)
                    .transition(reduceMotion ? .opacity : AnyTransition(.symbolEffect(.drawOn)))
            }
        }
        .frame(width: Layout.badgeSize, height: Layout.badgeSize)
        .animation(.settle, value: outcome.result)
        .animation(.settle, value: started)
    }

    @ViewBuilder
    private func Message(_ result: OriginRefresher.Outcome?, started: Bool) -> some View {
        switch result {
        case nil: Text(started ? "Checking" : "Queued")
        case .added(let count): Text("^[\(count) new chapter](inflect: true)")
        case .unchanged: Text("Up to date")
        case .failed(let reason): Text(reason)
        case .cancelled: Text("Stopped")
        }
    }

    @ViewBuilder
    private func Unavailable(_ failure: Failure) -> some View {
        ContentUnavailableView {
            Label(
                failure.title,
                systemImage: failure.isRetryable ? "exclamationmark.triangle" : "questionmark.circle"
            )
        } description: {
            Text(failure.message)
        } actions: {
            if failure.isRetryable {
                Button("Try Again") {
                    Task { await vm?.load() }
                }
            }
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

    private func requestMark(_ vm: DetailsViewModel, read: Bool, numbers: [Double]) {
        if let request = vm.markRequest(read: read, numbers: numbers) {
            marking = request
        } else {
            Task { await vm.mark(read: read, numbers: numbers) }
        }
    }

    private func commit(_ request: DetailsViewModel.MarkRequest) {
        marking = nil
        markCommitted = request.id
        Task { await vm?.mark(read: request.read, numbers: request.numbers) }
    }

    private func Content(_ vm: DetailsViewModel) -> some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space20) {
            Spacer()
                .frame(height: DetailsBackdrop.heroHeight)

            DetailsHeader(
                cover: vm.cover,
                referer: vm.referer,
                title: vm.title,
                authors: vm.authors,
                onOpenCovers: { showingCovers = true },
                onOpenTitles: { showingTitles = true },
                onSearchAll: { searchingAll = true }
            )

            DetailsActions(
                inLibrary: vm.inLibrary,
                isSaving: vm.isSaving,
                canToggle: vm.canToggleLibrary,
                canRefresh: vm.canRefresh,
                status: vm.status,
                collectionCount: vm.collections.count,
                onToggleLibrary: {
                    Task {
                        let adding = !vm.inLibrary
                        let wrote = await vm.toggleLibrary()
                        showingSetup = adding && wrote
                    }
                },
                onSetStatus: { status in Task { await vm.setStatus(status) } },
                onManageCollections: { showingCollections = true },
                onRefreshChapters: { Task { await vm.refreshChapters() } },
                onMarkAll: { read in requestMark(vm, read: read, numbers: vm.chapters.map(\.number)) },
                onEditDetails: { showingEdit = true },
                onMerge: { showingMerge = true },
                onDownloadUnread: {
                    guard let id = vm.seriesId else { return }
                    compositor.downloads.enqueue(unreadFor: id)
                },
                onDeleteDownloads: {
                    guard let id = vm.seriesId else { return }
                    compositor.downloads.delete(for: id)
                }
            )

            DetailsSynopsis(synopsis: vm.synopsis)

            if !vm.tags.isEmpty {
                DetailsTags(tags: vm.tags)
            }

            if vm.inLibrary {
                DetailsTracking(
                    accounts: vm.trackerAccounts,
                    links: vm.links,
                    localProgress: vm.localProgress,
                    needingSignIn: vm.trackersNeedingSignIn,
                    syncing: vm.syncingTrackers,
                    onLink: { tracker in linking = tracker },
                    onOpen: { link in managing = link },
                    onConnect: { showingTracking = true },
                    onRetry: { link in Task { await vm.retryTracker(link) } }
                )
            }

            if !vm.origins.isEmpty {
                DetailsSources(
                    origins: vm.origins,
                    retrying: vm.retrying,
                    onSetPrimary: { id in Task { await vm.setPrimary(id) } },
                    onReorder: { ids in Task { await vm.reorderOrigins(ids) } },
                    onRemove: { id in removing = vm.origins.first { $0.id == id } },
                    onRetry: { id in Task { await vm.retry(origin: id) } }
                )
            }

            DetailsMetadata(
                classification: vm.classification,
                publication: vm.publication,
                readCount: vm.readCount,
                totalCount: vm.chapters.count,
                lastFetchedDate: vm.lastMetadataFetch,
                lastReadDate: vm.lastReadDate
            )

            DetailsChapters(
                chapters: vm.chapters,
                isFetching: vm.isFetchingChapters,
                hasFetched: vm.hasFetchedChapters,
                sourceCount: vm.origins.count,
                showAllChapters: vm.showAllChapters,
                showHalfChapters: vm.showHalfChapters,
                onShowAllChapters: { on in Task { await vm.setShowAllChapters(on) } },
                onShowHalfChapters: { on in Task { await vm.setShowHalfChapters(on) } },
                onSources: { showingSourceOrder = true },
                onScanlators: { showingScanlatorOrder = true },
                onLanguages: { showingLanguageOrder = true },
                onMark: { read, numbers in requestMark(vm, read: read, numbers: numbers) },
                downloads: compositor.downloads,
                onDownload: { id in
                    compositor.downloads.enqueue(chapter: ChapterRecord.ID(rawValue: id))
                },
                onCancelDownload: { id in
                    compositor.downloads.cancel(chapter: ChapterRecord.ID(rawValue: id))
                },
                onDelete: { id in
                    compositor.downloads.delete(chapter: ChapterRecord.ID(rawValue: id))
                }
            ) { chapter in
                guard let target = vm.read(chapter) else { return }
                Task { await vm.open(chapter) }
                reading = target
            }
        }
        .padding(.horizontal, dimensions.spacing.space8)
        .padding(.bottom, dimensions.spacing.space48)
    }
}
