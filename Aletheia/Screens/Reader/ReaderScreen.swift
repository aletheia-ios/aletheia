//
//  ReaderScreen.swift
//  Aletheia
//
//  Created by Angelo Carasig on 5/8/2026.
//

import SwiftUI

struct ReaderScreen: View {
    let seriesId: SeriesRecord.ID
    let chapterId: ChapterRecord.ID
    let startingPage: Int?

    @Environment(\.compositor) var compositor
    @Environment(\.dismiss) var dismiss
    @Environment(\.dimensions) var dimensions
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.router) private var router

    @State var vm: ReaderViewModel?
    @State var presentation = ReaderPresentation()

    init(
        seriesId: SeriesRecord.ID,
        chapterId: ChapterRecord.ID,
        startingPage: Int? = nil
    ) {
        self.seriesId = seriesId
        self.chapterId = chapterId
        self.startingPage = startingPage
    }

    var detector: Compositor.Detector { compositor.detector }

    private var phase: LoadPhase {
        if vm?.engine != nil { .content } else if vm?.failure != nil { .failed } else { .pending }
    }

    func load(_ model: ReaderViewModel) async {
        await model.load()
        model.onFindText = { page in
            presentation.startWand(
                pages: [page], translates: false, translation: model.translation, detector: detector
            )
        }
        if model.incognitoMode != .off { presentation.showIncognitoNotice(model.incognitoMode) }
        model.flashTapZones()
    }

    var body: some View {
        sheets(
            ZStack {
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
                        Unavailable(failure, vm: vm)
                            .transition(.opacity)
                    }
                default:
                    ReaderSkeleton()
                        .transition(.opacity)

                    ReaderPendingChrome(
                        hasModel: vm != nil,
                        onInfo: { presentation.showingInfo = true },
                        onComments: { presentation.showingComments = true },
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
                Signposts.begin(.readerFirstPage)
                let model = ReaderViewModel(
                    seriesId: seriesId,
                    chapterId: chapterId,
                    startingPage: startingPage,
                    database: compositor.database,
                    registry: compositor.registry,
                    trackers: compositor.trackers,
                    assets: compositor.assets,
                    downloads: compositor.downloads
                )
                vm = model
                compositor.recommendations.release("reader opened")

                await load(model)
            }
            .task(id: scenePhase) {
                guard scenePhase == .active else { return }
                await detector.load()
            }
        )
        .task(id: vm?.engine?.configuration.keepScreenOn) {
            UIApplication.shared.isIdleTimerDisabled =
                vm?.engine?.configuration.keepScreenOn ?? false
        }
        .onAppear { router.isReading = true }
        .onDisappear {
            router.isReading = false
            presentation.cancelNotice()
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
