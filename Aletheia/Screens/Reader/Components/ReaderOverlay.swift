//
//  ReaderOverlay.swift
//  Aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import SwiftUI

struct ReaderOverlay: View {
    let engine: ReaderEngine
    let translation: TranslationStore
    let sourceIcon: URL?
    let incognitoMode: IncognitoMode

    var onPreviousChapter: () -> Void
    var onNextChapter: () -> Void
    var onSeek: (Int) -> Void
    var onModeChange: (Orientation) -> Void
    var onFilters: () -> Void
    var onTranslate: () -> Void
    var onSpeedChange: (CGFloat) -> Void
    var onIntervalChange: (TimeInterval) -> Void
    var onChapters: () -> Void
    var onSources: () -> Void
    var onSettings: () -> Void
    var onIncognitoMode: (IncognitoMode) -> Void
    var onTapZones: () -> Void
    var onReload: () -> Void
    var onInfo: () -> Void
    var onComments: () -> Void
    var onDismiss: () -> Void

    @Environment(\.dimensions) private var dimensions
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var picks = 0

    fileprivate enum Layout {
        static let speedStep: CGFloat = 5
        static let settle: Animation = .snappy(duration: 0.25)
        static let identity: Animation = .snappy(duration: 0.3)
    }

    private var surface: Glass {
        .chrome(tint: engine.configuration.chromeTint)
    }

    var body: some View {
        VStack(spacing: dimensions.spacing.space12) {
            Header

            Spacer(minLength: 0)

            ChromeSatellites(
                tint: engine.configuration.chromeTint, onInfo: onInfo, onComments: onComments)

            if engine.isAutoScrolling {
                SpeedPanel
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            Controls
        }
        .padding(dimensions.screenMargin)
        .environment(\.colorScheme, .dark)
        .animation(Layout.settle, value: engine.isAutoScrolling)
        .sensoryFeedback(.selection, trigger: picks)
    }
}

// MARK: - Header

extension ReaderOverlay {
    fileprivate var Header: some View {
        GlassEffectContainer(spacing: dimensions.spacing.space8) {
            HStack(spacing: dimensions.spacing.space8) {
                SourceButton

                Identity

                Spacer(minLength: 0)

                if incognitoMode != .off { IncognitoMenu }

                ChromeCircular(
                    "gearshape", tint: engine.configuration.chromeTint,
                    label: "Reader Settings", action: onSettings)

                ChromeCircular(
                    "xmark", tint: engine.configuration.chromeTint,
                    label: "Close", action: onDismiss)
            }
            .animation(Layout.identity, value: sourceIcon)
            .animation(Layout.identity, value: incognitoMode)
        }
    }

    fileprivate var IncognitoMenu: some View {
        ChromeMenu("Incognito", value: incognitoMode.status, symbol: incognitoMode.symbol, menu: incognitoMenu)
            .frame(width: dimensions.size.control, height: dimensions.size.control)
            .glassEffect(surface, in: .circle)
            .contentShape(.circle)
    }

    @ViewBuilder
    fileprivate var SourceButton: some View {
        if let sourceIcon {
            SourceIcon(
                sourceIcon, size: dimensions.size.control,
                cornerRadius: dimensions.size.control / 2
            )
            .contentShape(.circle)
                .chromeTappable(action: onSources)
                .accessibilityLabel("Switch Source")
                .id(sourceIcon)
                .transition(.opacity.combined(with: .scale))
        } else {
            ChromeIcon("book.closed")
                .frame(width: dimensions.size.control, height: dimensions.size.control)
                .glassEffect(surface, in: .circle)
                .contentShape(.circle)
                .chromeTappable(action: onSources)
                .accessibilityLabel("Switch Source")
        }
    }

    fileprivate var Identity: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
            if let chapter = engine.current {
                Text("Chapter \(ReadingFormat.number(chapter.number))")
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                    .contentTransition(.numericText(value: chapter.number))
                    .transition(.replace(reduceMotion: reduceMotion))
            } else {
                ChromePlaceholder()
                    .transition(.replace(reduceMotion: reduceMotion))
            }

            if let subtitle {
                Text(subtitle)
                    .font(.caption2)
                    .lineLimit(1)
                    .id(subtitle)
                    .transition(.opacity)
            }
        }
        .padding(.horizontal, dimensions.spacing.space12)
        .frame(height: dimensions.size.control)
        .glassEffect(surface, in: .capsule)
        .contentShape(.rect)
        .chromeTappable(action: onChapters)
        .animation(Layout.identity, value: engine.current?.id)
    }

    fileprivate var subtitle: String? {
        guard let chapter = engine.current else { return nil }
        return ReadingFormat.title(chapter.title, chapter: chapter.number)
    }
}

// MARK: - Controls

extension ReaderOverlay {
    fileprivate var Controls: some View {
        ChromePanel(tint: engine.configuration.chromeTint) {
            SeekRow
        } bottom: {
            HStack(spacing: dimensions.spacing.space4) {
                LeadingActions
                Spacer(minLength: 0)
                ReaderPosition(engine: engine)
                Spacer(minLength: 0)
                TrailingActions
            }
        }
    }

    fileprivate var SeekRow: some View {
        HStack(spacing: dimensions.spacing.space12) {
            ChromeStep(
                "chevron.backward", label: "Previous Chapter", enabled: engine.canGoPrevious,
                action: onPreviousChapter)
            ReaderScrubber(engine: engine, onSeek: onSeek)
            ChromeStep(
                "chevron.forward", label: "Next Chapter", enabled: engine.canGoNext,
                action: onNextChapter)
        }
        .environment(
            \.layoutDirection,
            engine.configuration.mode.resolved == .rightToLeft ? .rightToLeft : .leftToRight)
    }

    fileprivate var LeadingActions: some View {
        HStack(spacing: dimensions.spacing.space4) {
            AutoScrollToggle
            TranslateToggle
            FiltersButton
        }
    }

    fileprivate var TrailingActions: some View {
        HStack(spacing: dimensions.spacing.space4) {
            ModeMenu
            Action("hand.tap", label: "Tap Zones", action: onTapZones)
            Action("arrow.clockwise", label: "Reload Chapter", action: onReload)
                .disabled(engine.isLoading)
                .opacity(engine.isLoading ? ChromeMetrics.disabledOpacity : 1)
        }
    }

}

private struct ReaderPosition: View {
    let engine: ReaderEngine

    var body: some View {
        Text(engine.pageCount > 0 ? "\(engine.page + 1) / \(engine.pageCount)" : "-")
            .font(.subheadline)
            .fontWeight(.semibold)
            .monospacedDigit()
            .contentTransition(.numericText())
    }
}

private struct ReaderScrubber: View {
    let engine: ReaderEngine
    let onSeek: (Int) -> Void

    @State private var scrubbing = false

    var body: some View {
        let page = engine.page
        let count = engine.pageCount

        if count > 1 {
            Slider(
                value: Binding(
                    get: { Double(page) },
                    set: { onSeek(Int($0)) }
                ),
                in: 0...Double(count - 1),
                step: 1,
                onEditingChanged: { scrubbing = $0 }
            )
            .disabled(engine.isLoading)
            .accessibilityLabel("Page")
            .accessibilityValue("\(page + 1) of \(count)")
            .opacity(engine.isLoading ? ChromeMetrics.disabledOpacity : 1)
            .sensoryFeedback(trigger: page) { _, _ in scrubbing ? .selection : nil }
        } else {
            Capsule()
                .fill(.tertiary)
                .frame(height: ChromeMetrics.track)
                .frame(maxWidth: .infinity)
        }
    }
}

// MARK: - Buttons

extension ReaderOverlay {
    fileprivate var AutoScrollToggle: some View {
        Action(
            engine.isAutoScrolling ? "pause.fill" : "timer",
            label: engine.isAutoScrolling ? "Pause Auto Scroll" : "Auto Scroll",
            feedback: .impact(weight: .medium),
            action: { engine.toggleAutoScroll() }
        )
        .disabled(engine.error != nil)
        .opacity(engine.error != nil ? ChromeMetrics.disabledOpacity : 1)
    }

    fileprivate var TranslateToggle: some View {
        Action(
            translation.mode.isActive ? "translate" : "character.bubble",
            label: "Translate",
            feedback: .impact(weight: .medium),
            action: onTranslate
        )
    }

    fileprivate var FiltersButton: some View {
        Action(
            filtering ? "circle.lefthalf.filled.inverse" : "circle.lefthalf.filled",
            label: "Page Filters",
            action: onFilters)
    }

    fileprivate var ModeMenu: some View {
        ChromeMenu(
            "Reading Mode",
            value: engine.configuration.mode.resolved.label,
            symbol: icon(for: engine.configuration.mode.resolved),
            menu: modeMenu
        )
        .frame(width: dimensions.touchTarget, height: dimensions.touchTarget)
        .contentShape(.circle)
        .disabled(engine.error != nil)
        .opacity(engine.error != nil ? ChromeMetrics.disabledOpacity : 1)
    }

    fileprivate var SpeedPanel: some View {
        HStack(spacing: dimensions.spacing.space12) {
            ChromeIcon("tortoise.fill")

            if engine.configuration.mode.isContinuous {
                Slider(
                    value: speedBinding,
                    in: ReaderConfiguration.Defaults
                        .minAutoScrollSpeed...ReaderConfiguration.Defaults.maxAutoScrollSpeed,
                    step: Layout.speedStep
                )
            } else {
                Slider(
                    value: intervalBinding,
                    in: ReaderConfiguration.Defaults
                        .minAutoAdvanceInterval...ReaderConfiguration.Defaults
                        .maxAutoAdvanceInterval
                )
            }

            ChromeIcon("hare.fill")
        }
        .padding(.horizontal, dimensions.spacing.space16)
        .padding(.vertical, dimensions.spacing.space12)
        .glassEffect(surface, in: .capsule)
    }

    fileprivate var modes: [Orientation] {
        [.infinite, .vertical, .leftToRight, .rightToLeft]
    }

    fileprivate var modeMenu: UIMenu {
        UIMenu(
            options: .singleSelection,
            children: modes.map { mode in
                UIAction(
                    title: mode.label,
                    image: UIImage(systemName: icon(for: mode)),
                    state: mode == engine.configuration.mode.resolved ? .on : .off
                ) { _ in
                    modeBinding.wrappedValue = mode
                }
            })
    }

    fileprivate var incognitoMenu: UIMenu {
        UIMenu(
            children: [
                UIMenu(
                    title: incognitoMode.status,
                    options: .displayInline,
                    children: [
                        UIAction(
                            title: "Keep Progress and Trackers",
                            state: incognitoMode.keepsProgress ? .on : .off
                        ) { _ in
                            var mode = incognitoMode
                            mode.keepsProgress.toggle()
                            pick(onIncognitoMode)(mode)
                        },
                        UIAction(title: "Turn Off Incognito") { _ in
                            pick(onIncognitoMode)(.off)
                        },
                    ])
            ])
    }

    fileprivate func icon(for mode: Orientation) -> String {
        switch mode.resolved {
        case .infinite: "arrow.down.to.line"
        case .vertical: "square.stack"
        case .leftToRight: "arrow.right"
        case .rightToLeft: "arrow.left"
        case .unknown: "arrow.right"
        }
    }

    fileprivate var filtering: Bool {
        let configuration = engine.configuration
        return configuration.dim > 0
            || configuration.warmth != 0
            || configuration.grayscale
    }

    fileprivate var modeBinding: Binding<Orientation> {
        Binding(get: { engine.configuration.mode.resolved }, set: pick(onModeChange))
    }

    fileprivate func pick<Value>(_ change: @escaping (Value) -> Void) -> (Value) -> Void {
        { value in
            picks += 1
            change(value)
        }
    }

    fileprivate var speedBinding: Binding<CGFloat> {
        Binding(get: { engine.configuration.autoScrollSpeed }, set: onSpeedChange)
    }

    fileprivate var intervalBinding: Binding<TimeInterval> {
        let span =
            ReaderConfiguration.Defaults.minAutoAdvanceInterval
            + ReaderConfiguration.Defaults.maxAutoAdvanceInterval

        return Binding(
            get: { span - engine.configuration.autoAdvanceInterval },
            set: { onIntervalChange(span - $0) }
        )
    }
}

// MARK: - Primitives

extension ReaderOverlay {
    fileprivate func Action(
        _ name: String,
        label: LocalizedStringKey,
        feedback: SensoryFeedback = .impact(weight: .light),
        action: @escaping () -> Void
    ) -> some View {
        ChromeAction(name, label: label, feedback: feedback, action: action)
    }
}
