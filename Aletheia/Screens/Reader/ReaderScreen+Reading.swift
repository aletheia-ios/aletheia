//
//  ReaderScreen+Reading.swift
//  Aletheia
//
//  Created by Angelo Carasig on 1/12/2026.
//

import SwiftUI

extension ReaderScreen {
    @ViewBuilder
    func Reading(_ vm: ReaderViewModel, _ engine: ReaderEngine) -> some View {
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

            if vm.tapZones.isFlashing {
                ReaderTapZoneMap(layout: vm.tapZones.layout, reversed: vm.tapZonesReversed)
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

            if vm.chrome == .translating {
                TranslationBorder(mode: vm.translation.mode)
                    .transition(.opacity)
            }

            if vm.chrome == .translating {
                TranslationOverlay(
                    engine: engine,
                    translation: vm.translation,
                    engineChoice: presentation.translationEngine,
                    onWand: {
                        guard !vm.translation.wanding else { return }

                        presentation.startWand(
                            pages: engine.visiblePages, translation: vm.translation,
                            detector: detector)
                    },
                    onUndo: { vm.translation.undo() },
                    onErase: { vm.translation.erase() },
                    onList: { presentation.showingTranslationMarkers = true },
                    onEngine: { presentation.showingTranslationEngines = true },
                    onSettings: { presentation.showingTranslationOptions = true },
                    onDone: { vm.translation.mode = .off }
                )
                .transition(.opacity)
            }

            if vm.chrome == .standard {
                ReaderOverlay(
                    engine: engine,
                    translation: vm.translation,
                    sourceIcon: vm.sources.icon(for: engine.current?.id),
                    incognitoMode: vm.incognitoMode,
                    onPreviousChapter: { Task { await engine.previousChapter() } },
                    onNextChapter: { Task { await engine.nextChapter() } },
                    onSeek: { engine.goToPage($0) },
                    onModeChange: { mode in
                        vm.setMode(mode)
                        vm.flashTapZones()
                    },
                    onFilters: { presentation.showingFilters = true },
                    onTranslate: { presentation.translate(vm.translation) },
                    onSpeedChange: { vm.setAutoScrollSpeed($0) },
                    onIntervalChange: { vm.setAutoAdvanceInterval($0) },
                    onChapters: { presentation.showingChapters = true },
                    onSources: {
                        guard engine.current != nil else { return }
                        presentation.showingSources = true
                    },
                    onSettings: { presentation.showingSettings = true },
                    onIncognitoMode: { mode in Task { await vm.setIncognitoMode(mode) } },
                    onTapZones: { vm.isShowingTapZones = true },
                    onReload: { presentation.confirmingReload = true },
                    onInfo: { presentation.showingInfo = true },
                    onComments: { presentation.showingComments = true },
                    onDismiss: { dismiss() }
                )
                .transition(.opacity)
            }

            if let incognitoNotice = presentation.incognitoNotice {
                VStack {
                    ReaderIncognitoNotice(mode: incognitoNotice)
                        .padding(.top, dimensions.size.control + dimensions.spacing.space16)

                    Spacer(minLength: 0)
                }
                .padding(.horizontal, dimensions.screenMargin)
                .allowsHitTesting(false)
                .transition(.blurReplace)
            }

            if case .saved(let id) = vm.bookmarkOutcome {
                Banner(
                    "Saved to Panels",
                    message: "Tap to add a note",
                    systemImage: "bookmark.fill",
                    tone: .success,
                    action: {
                        vm.bookmarkOutcome = nil
                        presentation.notingBookmark = id
                    }
                )
                .padding(.horizontal, dimensions.screenMargin)
                .padding(.bottom, dimensions.touchTarget + dimensions.spacing.space24)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .task {
                    #if DEBUG
                        if DemoMode.holds("reader-banner") { return }
                    #endif

                    try? await Task.sleep(for: ReaderPresentation.Notice.bookmark)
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

    func Failed(_ error: ReaderError, engine: ReaderEngine) -> some View {
        UnavailableView(
            error.errorDescription ?? "Something Went Wrong",
            systemImage: "exclamationmark.triangle"
        ) {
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

    func Unavailable(_ failure: Failure, vm: ReaderViewModel) -> some View {
        UnavailableView(failure.title, systemImage: "book.closed") {
            Text(failure.message)
        } actions: {
            if failure.isRetryable {
                Button("Try Again") {
                    Task { await load(vm) }
                }
                .buttonStyle(.glassProminent)
            }
            Button("Go Back") { dismiss() }
        }
    }
}
