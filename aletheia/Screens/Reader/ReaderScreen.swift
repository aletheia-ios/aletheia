//
//  ReaderScreen.swift
//  aletheia
//
//  Created by Angelo Carasig on 5/8/2026.
//

import SwiftUI

struct ReaderScreen: View {
    let seriesId: SeriesRecord.ID
    let chapterId: ChapterRecord.ID
    let startingPage: Int?

    @Environment(\.compositor) private var compositor
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dimensions) private var dimensions
    @Environment(\.scenePhase) private var scenePhase

    @State private var vm: ReaderViewModel?
    @State private var showingChapters = false
    @State private var showingSources = false
    @State private var showingSettings = false
    @State private var showingFilters = false
    @State private var showingInfo = false
    @State private var showingComments = false
    @State private var showingTranslationTerms = false
    @State private var showingTranslationOptions = false
    @State private var showingTranslationEngines = false
    @State private var showingWandUnavailable = false
    @State private var showingTranslationMarkers = false
    @State private var confirmingReload = false
    @State private var translationEngine = TranslationConfiguration.engine
    @State private var incognitoNotice: IncognitoMode?
    @State private var pendingIncognitoNotice: IncognitoMode?
    @State private var incognitoNoticeTask: Task<Void, Never>?
    @State private var notingBookmark: PanelBookmarkRecord.ID?
    @State private var panelNote = ""

    init(
        seriesId: SeriesRecord.ID,
        chapterId: ChapterRecord.ID,
        startingPage: Int? = nil
    ) {
        self.seriesId = seriesId
        self.chapterId = chapterId
        self.startingPage = startingPage
    }

    private enum Notice {
        static let settle: Animation = .snappy(duration: 0.25)
        static let incognito: Duration = .seconds(1.5)
        static let bookmark: Duration = .seconds(4)
    }

    private var detector: Compositor.Detector { compositor.detector }

    private var phase: LoadPhase {
        if vm?.engine != nil { .content } else if vm?.failure != nil { .failed } else { .pending }
    }

    private func translate(_ vm: ReaderViewModel) {
        guard !vm.translation.mode.isActive else {
            vm.translation.mode = .off
            return
        }

        if vm.translation.termsSeen {
            vm.translation.mode = .painting
        } else {
            showingTranslationTerms = true
        }
    }

    private func bookmarkHaptic(
        _ old: ReaderViewModel.BookmarkOutcome?, _ new: ReaderViewModel.BookmarkOutcome?
    ) -> SensoryFeedback? {
        switch new {
        case .saved: .success
        case .failed: .error
        case nil: nil
        }
    }

    private func showIncognitoNotice(_ mode: IncognitoMode) {
        incognitoNoticeTask?.cancel()
        withAnimation(Notice.settle) { incognitoNotice = mode }

        incognitoNoticeTask = Task { @MainActor in
            try? await Task.sleep(for: Notice.incognito)
            guard !Task.isCancelled else { return }
            withAnimation(Notice.settle) { incognitoNotice = nil }
        }
    }

    var body: some View {
        let save = vm?.pageSave
        let wandFailed = vm?.translation.wandFailed ?? false

        return ZStack {
            Color.black
                .ignoresSafeArea()

            switch phase {
            case .content:
                if let vm, let engine = vm.engine {
                    Reading(vm, engine)
                        .transition(.opacity)
                }
            case .failed:
                if let vm, let failure = vm.failure {
                    Unavailable(failure)
                        .transition(.opacity)
                }
            default:
                ReaderSkeleton()
                    .transition(.opacity)

                ReaderPendingChrome(
                    hasModel: vm != nil,
                    onInfo: { showingInfo = true },
                    onComments: { showingComments = true },
                    onDismiss: { dismiss() }
                )
                .transition(.opacity)
            }
        }
        .statusBarHidden(!(vm?.isOverlayVisible ?? true))
        .toolbarVisibility(.hidden, for: .navigationBar)
        .toolbarVisibility(.hidden, for: .tabBar)
        .animation(.settle, value: phase)
        .task {
            guard vm == nil else { return }
            let model = ReaderViewModel(
                seriesId: seriesId,
                chapterId: chapterId,
                startingPage: startingPage,
                database: compositor.database,
                registry: compositor.registry,
                trackers: compositor.trackers,
                assets: compositor.assets
            )
            vm = model
            compositor.recommendations.release()

            model.translation.detectorReady = detector.isReady

            await model.load()
            if model.incognitoMode != .off { showIncognitoNotice(model.incognitoMode) }
            model.flashTapZones()
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            await detector.load()
        }
        .onChange(of: detector.isReady) { _, ready in
            vm?.translation.detectorReady = ready
        }
        .sheet(
            isPresented: Binding(
                get: { vm?.isShowingTapZones ?? false }, set: { vm?.isShowingTapZones = $0 })
        ) {
            if let vm {
                ReaderTapZonePicker(
                    layout: vm.tapZone,
                    reversed: vm.tapZonesReversed,
                    isRightToLeft: vm.isReadingRightToLeft,
                    onSelect: { vm.setTapZone($0) },
                    onReverse: { vm.setTapZonesReversed($0) }
                )
            }
        }
        .sheet(isPresented: $showingChapters) {
            if let vm, let engine = vm.engine {
                ReaderChapterList(
                    seriesTitle: vm.seriesTitle,
                    slots: vm.slots,
                    current: engine.current?.number,
                    isLoading: vm.isLoadingSlots,
                    onSelect: { slot in
                        Task { await engine.jump(to: slot.chapter) }
                    }
                )
                .task { await vm.loadSlots() }
            }
        }
        .sheet(isPresented: $showingSources) {
            if let vm, let engine = vm.engine, let chapter = engine.current?.id {
                ReaderSourceSwitcher(
                    slot: vm.slot(for: engine.current?.number),
                    active: vm.activeRow(for: chapter),
                    isLoading: vm.isLoadingSlots,
                    onSelect: { option in
                        Task { await vm.swap(to: option, for: chapter) }
                    }
                )
                .task { await vm.loadSlots() }
            }
        }
        .sheet(isPresented: $showingComments) {
            if let vm {
                ReaderCommentsSheet(
                    slot: vm.slot(for: vm.engine?.current?.number),
                    isLoading: vm.isLoadingSlots,
                    supportsComments: { vm.supportsComments(slug: $0) },
                    fetch: { option, next in
                        try await vm.comments(for: option, next: next)
                    },
                    fetchReplies: { option, commentId in
                        try await vm.replies(for: option, commentId: commentId)
                    }
                )
                .task { await vm.loadSlots() }
            }
        }
        .sheet(item: Binding(get: { vm?.explainingGap }, set: { vm?.explainingGap = $0 })) { gap in
            ReaderGapSheet(gap: gap)
        }
        .alert(
            save?.title ?? "",
            isPresented: Binding(get: { save != nil }, set: { if !$0 { vm?.pageSave = nil } }),
            presenting: save
        ) { _ in
            Button("OK", role: .cancel) {}
        } message: { save in
            Text(save.message)
        }
        .alert("Reload Chapter?", isPresented: $confirmingReload) {
            Button("Reload", role: .destructive) {
                Task { await vm?.reloadCurrentChapter() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This loads the chapter again. Your place is kept.")
        }
        .alert(
            "Add a Note",
            isPresented: Binding(
                get: { notingBookmark != nil },
                set: {
                    if !$0 {
                        notingBookmark = nil
                        panelNote = ""
                    }
                }
            )
        ) {
            TextField("Note", text: $panelNote)
            Button("Save") {
                guard let id = notingBookmark else { return }
                Task { await vm?.setBookmarkNote(panelNote, for: id) }
                notingBookmark = nil
                panelNote = ""
            }
            Button("Cancel", role: .cancel) {}
        }
        .alert(
            "Couldn't Save to Panels",
            isPresented: Binding(
                get: {
                    guard case .failed = vm?.bookmarkOutcome else { return false }
                    return true
                },
                set: { if !$0 { vm?.bookmarkOutcome = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("The panel wasn't saved. Try again.")
        }
        .sensoryFeedback(trigger: vm?.bookmarkOutcome, bookmarkHaptic)
        .sheet(isPresented: $showingSettings, onDismiss: {
            guard let mode = pendingIncognitoNotice else { return }
            pendingIncognitoNotice = nil
            showIncognitoNotice(mode)
        }) {
            if let vm, let engine = vm.engine {
                ReaderSettingsSheet(
                    engine: engine,
                    incognitoMode: vm.incognitoMode,
                    onIncognitoMode: { mode in
                        Task {
                            await vm.setIncognitoMode(mode)
                            guard vm.incognitoMode == mode else { return }

                            if showingSettings {
                                pendingIncognitoNotice = mode
                            } else {
                                showIncognitoNotice(mode)
                            }
                        }
                    },
                    onPadding: { vm.setHorizontalPadding($0) },
                    onTint: { vm.setChromeTint($0) },
                    onKeepScreenOn: { vm.setKeepScreenOn($0) },
                    onPreload: { vm.setPrefetchCount($0) }
                )
            }
        }
        .sheet(isPresented: $showingInfo) {
            if let vm {
                ReaderInfoSheet(load: { await vm.info() })
            }
        }
        .sheet(isPresented: $showingFilters) {
            if let vm, let engine = vm.engine {
                ReaderFiltersSheet(
                    engine: engine,
                    onDim: { vm.setDim($0) },
                    onGrayscale: { vm.setGrayscale($0) },
                    onWarmth: { vm.setWarmth($0) }
                )
            }
        }
        .sheet(isPresented: $showingTranslationEngines) {
            TranslationEngineSwitcher(engine: $translationEngine) { choice in
                translationEngine = choice
                TranslationConfiguration.engine = choice
                TranslationConfiguration.expected = nil
            }
        }
        .sheet(isPresented: $showingTranslationOptions) {
            if let vm {
                TranslationOptionsSheet(translation: vm.translation)
            }
        }
        .sheet(isPresented: $showingWandUnavailable) {
            WandUnavailableSheet { showingWandUnavailable = false }
        }
        .alert(
            detector.phase == .downloading ? "Panel Detector Downloading" : "Couldn't Find Bubbles",
            isPresented: Binding(
                get: { wandFailed },
                set: { if !$0 { vm?.translation.wandFailed = false } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            if detector.phase == .downloading {
                Text("The wand works again once the download finishes.")
            } else {
                Text("Try the wand again. If it keeps failing, remove the Panel Detector in Settings > Translations, then get it again.")
            }
        }
        .sheet(isPresented: $showingTranslationMarkers) {
            if let vm {
                TranslationMarkerList(markers: vm.translation.placed()) { vm.show($0) }
            }
        }
        .sheet(isPresented: $showingTranslationTerms) {
            if let vm {
                TranslationTermsSheet {
                    vm.translation.termsSeen = true
                    vm.translation.mode = .painting
                }
            }
        }
        .task(id: vm?.engine?.configuration.keepScreenOn) {
            UIApplication.shared.isIdleTimerDisabled =
                vm?.engine?.configuration.keepScreenOn ?? false
        }
        .onDisappear {
            incognitoNoticeTask?.cancel()
            UIApplication.shared.isIdleTimerDisabled = false
            guard let vm else { return }
            Task { await vm.close() }
        }
        .onChange(of: scenePhase) { _, phase in
            guard let vm else { return }
            switch phase {
            case .background:
                Task { await vm.background() }
            case .active:
                Task { await vm.foreground() }
            default:
                break
            }
        }
    }
}

extension ReaderScreen {
    @ViewBuilder
    fileprivate func Reading(_ vm: ReaderViewModel, _ engine: ReaderEngine) -> some View {
        ZStack {
            ReaderSurface(engine: engine, translation: vm.translation)
                .ignoresSafeArea()
                .grayscale(engine.configuration.grayscale ? 1 : 0)
                .overlay {
                    let warmth = engine.configuration.warmth
                    let tone =
                        warmth < 0
                        ? ReaderConfiguration.Defaults.coolTone
                        : ReaderConfiguration.Defaults.warmthTone

                    Color(red: tone.red, green: tone.green, blue: tone.blue)
                        .blendMode(.multiply)
                        .opacity(abs(warmth))
                        .ignoresSafeArea()
                        .allowsHitTesting(false)
                }

            if engine.configuration.dim > 0 {
                Color.black
                    .opacity(engine.configuration.dim)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }

            if vm.isFlashingTapZones {
                ReaderTapZoneMap(layout: vm.tapZone, reversed: vm.tapZonesReversed)
                    .ignoresSafeArea()
                    .transition(.opacity)
            }

            if engine.isAutoScrolling, engine.configuration.mode.isPaged {
                ReaderCountdown(engine: engine)
                    .transition(.opacity)
            }

            if let error = engine.error {
                Failed(error, engine: engine)
            }

            if let incognitoNotice {
                VStack {
                    ReaderIncognitoNotice(mode: incognitoNotice)
                        .padding(.top, dimensions.size.control + dimensions.spacing.space16)

                    Spacer(minLength: 0)
                }
                .padding(.horizontal, dimensions.screenMargin)
                .allowsHitTesting(false)
                .transition(.move(edge: .top).combined(with: .opacity))
            }

            if vm.chrome == .translating {
                TranslationBorder(mode: vm.translation.mode)
                    .transition(.opacity)
            }

            if vm.chrome == .translating {
                TranslationOverlay(
                    engine: engine,
                    translation: vm.translation,
                    engineChoice: translationEngine,
                    incognitoMode: vm.incognitoMode,
                    onWand: {
                        guard vm.translation.detectorReady else {
                            if detector.phase == .missing {
                                showingWandUnavailable = true
                            } else {
                                vm.translation.wandFailed = true
                            }
                            return
                        }

                        vm.translation.wandFailed = false
                        vm.translation.wand = .init(
                            id: UUID(), pages: engine.visiblePages)
                    },
                    onUndo: { vm.translation.undo() },
                    onErase: { vm.translation.erase() },
                    onList: { showingTranslationMarkers = true },
                    onEngine: { showingTranslationEngines = true },
                    onSettings: { showingTranslationOptions = true },
                    onDone: { vm.translation.mode = .off }
                )
                .transition(.opacity)
            }

            if vm.chrome == .standard {
                ReaderOverlay(
                    engine: engine,
                    translation: vm.translation,
                    sourceIcon: vm.sourceIcon(for: engine.current?.id),
                    incognitoMode: vm.incognitoMode,
                    onPreviousChapter: { Task { await engine.previousChapter() } },
                    onNextChapter: { Task { await engine.nextChapter() } },
                    onSeek: { engine.goToPage($0) },
                    onModeChange: { mode in
                        vm.setMode(mode)
                        vm.flashTapZones()
                    },
                    onFilters: { showingFilters = true },
                    onTranslate: { translate(vm) },
                    onSpeedChange: { vm.setAutoScrollSpeed($0) },
                    onIntervalChange: { vm.setAutoAdvanceInterval($0) },
                    onChapters: { showingChapters = true },
                    onSources: {
                        guard engine.current != nil else { return }
                        showingSources = true
                    },
                    onSettings: { showingSettings = true },
                    onTapZones: { vm.isShowingTapZones = true },
                    onReload: { confirmingReload = true },
                    onInfo: { showingInfo = true },
                    onComments: { showingComments = true },
                    onDismiss: { dismiss() }
                )
                .transition(.opacity)
            }

            if case .saved(let id) = vm.bookmarkOutcome {
                Banner(
                    "Saved to Panels",
                    message: "Tap to add a note",
                    systemImage: "bookmark.fill",
                    tone: .success,
                    action: {
                        vm.bookmarkOutcome = nil
                        notingBookmark = id
                    }
                )
                .padding(.horizontal, dimensions.screenMargin)
                .padding(.bottom, dimensions.touchTarget + dimensions.spacing.space24)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .task {
                    try? await Task.sleep(for: Notice.bookmark)
                    guard vm.bookmarkOutcome == .saved(id) else { return }
                    withAnimation(.settle) { vm.bookmarkOutcome = nil }
                }
            }

        }
        .animation(.settle, value: vm.chrome)
        .animation(.settle, value: vm.bookmarkOutcome)
        .onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: .global)
        } action: { frame in
            vm.surfaceFrame = frame
        }
    }

    fileprivate func Failed(_ error: ReaderError, engine: ReaderEngine) -> some View {
        ContentUnavailableView {
            Label(
                error.errorDescription ?? "Something Went Wrong",
                systemImage: "exclamationmark.triangle")
        } description: {
            Text(error.failureReason ?? "")
        } actions: {
            if error.isRetryable {
                Button("Try Again") {
                    Task { await engine.retry() }
                }
                .buttonStyle(.glassProminent)
            }
            Button("Go Back") { dismiss() }
        }
        .background(.ultraThinMaterial)
    }

    fileprivate func Unavailable(_ failure: Failure) -> some View {
        ContentUnavailableView {
            Label(failure.title, systemImage: "book.closed")
        } description: {
            Text(failure.message)
        } actions: {
            Button("Go Back") { dismiss() }
        }
    }
}
