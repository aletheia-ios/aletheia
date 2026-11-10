//
//  ReaderOverlay.swift
//  Aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import SwiftUI

struct ReaderOverlay: View {
    static let track: CGFloat = 6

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
        static let disabledOpacity: Double = 0.35
        static let settle: Animation = .snappy(duration: 0.25)
        static let identity: Animation = .snappy(duration: 0.3)
        static let placeholderWidth: CGFloat = 84
        static let placeholderHeight: CGFloat = 12
        static let placeholderFill: Double = 0.12
    }

    private var surface: Glass {
        .chrome(tint: engine.configuration.chromeTint)
    }

    var body: some View {
        VStack(spacing: dimensions.spacing.space12) {
            Header

            Spacer(minLength: 0)

            Satellites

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

                Circular("gearshape", action: onSettings)
                    .accessibilityLabel("Reader Settings")

                Circular("xmark", action: onDismiss)
            }
            .animation(Layout.identity, value: sourceIcon)
            .animation(Layout.identity, value: incognitoMode)
        }
    }

    fileprivate var IncognitoMenu: some View {
        Menu {
            Section(incognitoMode.status) {
                Toggle(
                    "Keep Progress and Trackers",
                    isOn: Binding(get: { incognitoMode }, set: pick(onIncognitoMode)).keepsProgress)

                Button("Turn Off Incognito") { pick(onIncognitoMode)(.off) }
            }
        } label: {
            Icon(incognitoMode.symbol)
                .frame(width: dimensions.size.control, height: dimensions.size.control)
                .glassEffect(surface, in: .circle)
                .contentShape(.circle)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .accessibilityLabel("Incognito")
        .accessibilityValue(incognitoMode.status)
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
            Icon("book.closed")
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
                Text("Chapter \(chapter.number.formatted())")
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                    .contentTransition(.numericText(value: chapter.number))
                    .transition(.replace(reduceMotion: reduceMotion))
            } else {
                Capsule()
                    .fill(.white.opacity(Layout.placeholderFill))
                    .frame(width: Layout.placeholderWidth, height: Layout.placeholderHeight)
                    .shimmer()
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
        let title = chapter.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }

        let number = chapter.number.formatted()
        let redundant = ["chapter \(number)", "ch. \(number)", "ch \(number)", number]
        guard !redundant.contains(title.lowercased()) else { return nil }

        return title
    }
}

// MARK: - Controls

extension ReaderOverlay {
    fileprivate var Satellites: some View {
        HStack(spacing: 0) {
            Satellite("info", label: "Series info", action: onInfo)
            Spacer(minLength: 0)
            Satellite("bubble", label: "Comments", action: onComments)
        }
    }

    fileprivate func Satellite(
        _ name: String,
        label: String,
        action: @escaping () -> Void
    ) -> some View {
        GlassEffectContainer {
            Icon(name)
                .frame(width: dimensions.size.icon40, height: dimensions.size.icon40)
                .glassEffect(surface, in: .circle)
                .frame(width: dimensions.touchTarget, height: dimensions.touchTarget)
                .contentShape(.circle)
                .chromeTappable(action: action)
                .accessibilityLabel(label)
        }
    }

    fileprivate var Controls: some View {
        GlassEffectContainer(spacing: dimensions.spacing.space8) {
            VStack(spacing: dimensions.spacing.space12) {
                SeekRow
                HStack(spacing: dimensions.spacing.space4) {
                    LeadingActions
                    Spacer(minLength: 0)
                    ReaderPosition(engine: engine)
                    Spacer(minLength: 0)
                    TrailingActions
                }
            }
            .padding(dimensions.spacing.space16)
            .glassEffect(surface, in: .rect(cornerRadius: dimensions.radius.radius28))
        }
    }

    fileprivate var SeekRow: some View {
        HStack(spacing: dimensions.spacing.space12) {
            Step(
                "chevron.backward", label: "Previous Chapter", enabled: engine.canGoPrevious,
                action: onPreviousChapter)
            ReaderScrubber(engine: engine, onSeek: onSeek)
            Step(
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
                .opacity(engine.isLoading ? Layout.disabledOpacity : 1)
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
            .opacity(engine.isLoading ? ReaderOverlay.Layout.disabledOpacity : 1)
            .sensoryFeedback(trigger: page) { _, _ in scrubbing ? .selection : nil }
        } else {
            Capsule()
                .fill(.tertiary)
                .frame(height: ReaderOverlay.track)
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
        .opacity(engine.error != nil ? Layout.disabledOpacity : 1)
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
        Menu {
            Picker("Reading Mode", selection: modeBinding) {
                ForEach(modes, id: \.self) { mode in
                    Label(mode.label, systemImage: icon(for: mode)).tag(mode)
                }
            }
        } label: {
            Icon(icon(for: engine.configuration.mode.resolved))
                .frame(width: dimensions.size.icon40, height: dimensions.size.icon40)
                .frame(width: dimensions.touchTarget, height: dimensions.touchTarget)
                .contentShape(.circle)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .accessibilityLabel("Reading Mode")
        .accessibilityValue(engine.configuration.mode.resolved.label)
        .disabled(engine.error != nil)
        .opacity(engine.error != nil ? Layout.disabledOpacity : 1)
    }

    fileprivate var SpeedPanel: some View {
        HStack(spacing: dimensions.spacing.space12) {
            Icon("tortoise.fill")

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

            Icon("hare.fill")
        }
        .padding(.horizontal, dimensions.spacing.space16)
        .padding(.vertical, dimensions.spacing.space12)
        .glassEffect(surface, in: .capsule)
    }

    fileprivate var modes: [Orientation] {
        [.infinite, .vertical, .leftToRight, .rightToLeft]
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
    fileprivate func Icon(_ name: String) -> some View {
        ChromeIcon(name)
    }

    fileprivate func Circular(
        _ name: String,
        size: CGFloat? = nil,
        action: @escaping () -> Void
    ) -> some View {
        let side = size ?? dimensions.size.control

        return Icon(name)
            .frame(width: side, height: side)
            .glassEffect(surface, in: .circle)
            .contentShape(.circle)
            .chromeTappable(action: action)
    }

    fileprivate func Action(
        _ name: String,
        label: LocalizedStringKey,
        feedback: SensoryFeedback = .impact(weight: .light),
        action: @escaping () -> Void
    ) -> some View {
        ChromeAction(name, label: label, feedback: feedback, action: action)
    }

    fileprivate func Step(
        _ name: String, label: LocalizedStringKey, enabled: Bool, action: @escaping () -> Void
    ) -> some View {
        Icon(name)
            .frame(width: dimensions.size.icon32, height: dimensions.size.icon32)
            .frame(width: dimensions.touchTarget, height: dimensions.touchTarget)
            .contentShape(.circle)
            .chromeTappable(action: action)
            .accessibilityLabel(label)
            .disabled(!enabled)
            .opacity(enabled ? 1 : Layout.disabledOpacity)
    }
}
