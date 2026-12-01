//
//  ReaderScreen+Sheets.swift
//  Aletheia
//
//  Created by Angelo Carasig on 1/12/2026.
//

import SwiftUI

extension ReaderScreen {
    @ViewBuilder
    func sheets(_ content: some View) -> some View {
        let save = vm?.pageSave
        let wandFailed = vm?.translation.wandFailed ?? false

        content
            .sheet(
                isPresented: Binding(
                    get: { vm?.isShowingTapZones ?? false }, set: { vm?.isShowingTapZones = $0 })
            ) {
                if let vm {
                    ReaderTapZonePicker(
                        layout: vm.tapZones.layout,
                        reversed: vm.tapZonesReversed,
                        isRightToLeft: vm.isReadingRightToLeft,
                        onSelect: { vm.setTapZone($0) },
                        onReverse: { vm.setTapZonesReversed($0) }
                    )
                }
            }
            .sheet(isPresented: $presentation.showingChapters) {
                if let vm, let engine = vm.engine {
                    ReaderChapterList(
                        seriesTitle: vm.seriesTitle,
                        slots: vm.sources.slots,
                        current: engine.current?.number,
                        isLoading: vm.sources.isLoadingSlots,
                        onSelect: { slot in
                            Task { await engine.jump(to: slot.chapter) }
                        }
                    )
                    .task { await vm.loadSlots() }
                }
            }
            .sheet(isPresented: $presentation.showingSources) {
                if let vm, let engine = vm.engine, let chapter = engine.current?.id {
                    ReaderSourceSwitcher(
                        slot: vm.sources.slot(for: engine.current?.number),
                        active: vm.sources.activeRow(for: chapter),
                        isLoading: vm.sources.isLoadingSlots,
                        onSelect: { option in
                            Task { await vm.swap(to: option, for: chapter) }
                        }
                    )
                    .task { await vm.loadSlots() }
                }
            }
            .sheet(isPresented: $presentation.showingComments) {
                if let vm {
                    ReaderCommentsSheet(
                        slot: vm.sources.slot(for: vm.engine?.current?.number),
                        isLoading: vm.sources.isLoadingSlots,
                        supportsComments: { vm.sources.supportsComments(slug: $0) },
                        fetch: { option, next in
                            try await vm.sources.comments(for: option, next: next)
                        },
                        fetchReplies: { option, commentId in
                            try await vm.sources.replies(for: option, commentId: commentId)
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
            .alert("Reload Chapter?", isPresented: $presentation.confirmingReload) {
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
                    get: { presentation.notingBookmark != nil },
                    set: { if !$0 { presentation.endNote() } }
                )
            ) {
                TextField("Note", text: $presentation.panelNote)
                Button("Save") {
                    guard let id = presentation.notingBookmark else { return }
                    Task { await vm?.setBookmarkNote(presentation.panelNote, for: id) }
                    presentation.endNote()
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
            .sheet(isPresented: $presentation.showingSettings) {
                if let vm, let engine = vm.engine {
                    ReaderSettingsSheet(
                        engine: engine,
                        incognitoMode: vm.incognitoMode,
                        onIncognitoMode: { mode in
                            Task { await vm.setIncognitoMode(mode) }
                        },
                        onPadding: { vm.setHorizontalPadding($0) },
                        onTint: { vm.setChromeTint($0) },
                        onKeepScreenOn: { vm.setKeepScreenOn($0) },
                        onPreload: { vm.setPrefetchCount($0) }
                    )
                }
            }
            .sheet(isPresented: $presentation.showingInfo) {
                if let vm {
                    ReaderInfoSheet(load: { await vm.info() })
                }
            }
            .sheet(isPresented: $presentation.showingFilters) {
                if let vm, let engine = vm.engine {
                    ReaderFiltersSheet(
                        engine: engine,
                        onDim: { vm.setDim($0) },
                        onGrayscale: { vm.setGrayscale($0) },
                        onWarmth: { vm.setWarmth($0) }
                    )
                }
            }
            .sheet(isPresented: $presentation.showingTranslationEngines) {
                TranslationEngineSwitcher(engine: $presentation.translationEngine) { choice in
                    presentation.translationEngine = choice
                    TranslationConfiguration.engine = choice
                    TranslationConfiguration.expected = nil
                }
            }
            .sheet(isPresented: $presentation.showingTranslationOptions) {
                if let vm {
                    TranslationOptionsSheet(translation: vm.translation)
                }
            }
            .sheet(item: $presentation.wandUnavailable) { reason in
                WandUnavailableSheet(reason: reason)
            }
            .alert(
                "Couldn't Find Bubbles",
                isPresented: Binding(
                    get: { wandFailed },
                    set: { if !$0 { vm?.translation.wandFailed = false } }
                )
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Try the wand again. If it keeps failing, remove the Panel Detector in Settings > Translations, then get it again.")
            }
            .sheet(isPresented: $presentation.showingTranslationMarkers) {
                if let vm {
                    TranslationMarkerList(markers: vm.translation.placed()) { vm.show($0) }
                }
            }
            .sheet(isPresented: $presentation.showingTranslationTerms) {
                if let vm {
                    TranslationTermsSheet {
                        vm.translation.termsSeen = true
                        vm.translation.mode = .painting
                    }
                }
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
}
