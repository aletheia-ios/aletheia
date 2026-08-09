//
//  ReaderOverlay.swift
//  aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import SwiftUI

struct ReaderOverlay: View {
    let engine: ReaderEngine
    let sourceIcon: ImageResource?

    var onPreviousChapter: () -> Void
    var onNextChapter: () -> Void
    var onSeek: (Int) -> Void
    var onModeChange: (Orientation) -> Void
    var onDimChange: (Double) -> Void
    var onSpeedChange: (CGFloat) -> Void
    var onIntervalChange: (TimeInterval) -> Void
    var onChapters: () -> Void
    var onSources: () -> Void
    var onSettings: () -> Void
    var onTapZones: () -> Void
    var onDismiss: () -> Void

    @Environment(\.dimensions) private var dimensions
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var scrubbing = false
    @State private var scrubValue: Double = 0

    private enum Layout {
        static let track: CGFloat = 6
        static let disabledOpacity: Double = 0.35
        static let tintOpacity: Double = 0.2
        static let settle: Animation = .snappy(duration: 0.25)
        static let identity: Animation = .snappy(duration: 0.3)
        static let placeholderWidth: CGFloat = 84
        static let placeholderHeight: CGFloat = 12
        static let placeholderFill: Double = 0.12
    }

    private var surface: Glass {
        .clear.tint(.black.opacity(engine.configuration.chromeTint)).interactive()
    }

    var body: some View {
        VStack(spacing: dimensions.spacing.space12) {
            Header

            Spacer(minLength: 0)

            if engine.isAutoScrolling {
                SpeedPanel
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            Controls
        }
        .padding(dimensions.screenMargin)
        .environment(\.colorScheme, .dark)
        .animation(Layout.settle, value: engine.isAutoScrolling)
    }
}

// MARK: - Header

private extension ReaderOverlay {
    var Header: some View {
        GlassEffectContainer(spacing: dimensions.spacing.space8) {
            HStack(spacing: dimensions.spacing.space8) {
                SourceButton

                Identity

                Spacer(minLength: 0)

                Circular("gearshape", action: onSettings)

                Circular("xmark", action: onDismiss)
            }
            .animation(Layout.identity, value: sourceIcon)
        }
    }

    @ViewBuilder
    var SourceButton: some View {
        if let sourceIcon {
            Image(sourceIcon)
                .resizable()
                .scaledToFill()
                .frame(width: dimensions.size.control, height: dimensions.size.control)
                .clipShape(.circle)
                .contentShape(.circle)
                .tappable(action: onSources)
                .id(sourceIcon)
                .transition(.opacity.combined(with: .scale))
        } else {
            Icon("book.closed")
                .frame(width: dimensions.size.control, height: dimensions.size.control)
                .glassEffect(surface, in: .circle)
                .contentShape(.circle)
                .tappable(action: onSources)
        }
    }

    var Identity: some View {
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
        .tappable(action: onChapters)
        .animation(Layout.identity, value: engine.current?.id)
    }

    var subtitle: String? {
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

private extension ReaderOverlay {
    var Controls: some View {
        GlassEffectContainer(spacing: dimensions.spacing.space8) {
            VStack(spacing: dimensions.spacing.space12) {
                SeekRow
                HStack(spacing: dimensions.spacing.space4) {
                    LeadingActions
                    Spacer(minLength: 0)
                    Position
                    Spacer(minLength: 0)
                    TrailingActions
                }
            }
            .padding(dimensions.spacing.space16)
            .glassEffect(surface, in: .rect(cornerRadius: dimensions.radius.radius28))
        }
    }

    var SeekRow: some View {
        HStack(spacing: dimensions.spacing.space12) {
            Step("chevron.left", enabled: engine.canGoPrevious, action: onPreviousChapter)
            Scrubber
            Step("chevron.right", enabled: engine.canGoNext, action: onNextChapter)
        }
    }

    var LeadingActions: some View {
        HStack(spacing: dimensions.spacing.space4) {
            AutoScrollToggle
            DimMenu
        }
    }

    var TrailingActions: some View {
        HStack(spacing: dimensions.spacing.space4) {
            ModeMenu
            Action("hand.tap", action: onTapZones)
        }
    }

    var Position: some View {
        Text(position)
            .font(.subheadline)
            .fontWeight(.semibold)
            .monospacedDigit()
            .contentTransition(.numericText())
    }

    var position: String {
        guard engine.pageCount > 0 else { return "-" }
        let current = engine.page
        return "\((scrubbing ? Int(scrubValue) : current) + 1) / \(engine.pageCount)"
    }
}

// MARK: - Scrubber

private extension ReaderOverlay {
    @ViewBuilder
    var Scrubber: some View {
        let page = engine.page

        if engine.pageCount > 1 {
            Slider(
                value: Binding(
                    get: { scrubbing ? scrubValue : Double(page) },
                    set: { value in
                        scrubValue = value
                        onSeek(Int(value))
                    }
                ),
                in: 0...Double(engine.pageCount - 1),
                step: 1,
                onEditingChanged: { editing in
                    scrubbing = editing
                    if editing {
                        scrubValue = Double(engine.page)
                    } else {
                        onSeek(Int(scrubValue))
                    }
                }
            )
            .disabled(engine.isLoading)
            .opacity(engine.isLoading ? Layout.disabledOpacity : 1)
            .sensoryFeedback(.selection, trigger: scrubbing ? Int(scrubValue) : page)
        } else {
            Capsule()
                .fill(.tertiary)
                .frame(height: Layout.track)
                .frame(maxWidth: .infinity)
        }
    }
}

// MARK: - Buttons

private extension ReaderOverlay {
    var AutoScrollToggle: some View {
        Action(
            engine.isAutoScrolling ? "pause.fill" : "play.fill",
            action: { engine.toggleAutoScroll() }
        )
        .disabled(engine.error != nil)
        .opacity(engine.error != nil ? Layout.disabledOpacity : 1)
    }

    var DimMenu: some View {
        Menu {
            Picker("Dim", selection: dimBinding) {
                Text("Off").tag(0.0)
                Text("Low").tag(0.2)
                Text("Medium").tag(0.4)
                Text("High").tag(ReaderConfiguration.Defaults.maxDim)
            }
        } label: {
            Icon(engine.configuration.dim > 0 ? "moon.fill" : "moon")
                .frame(width: dimensions.size.icon40, height: dimensions.size.icon40)
                .contentShape(.circle)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
    }

    var ModeMenu: some View {
        Menu {
            Picker("Reading Mode", selection: modeBinding) {
                ForEach(modes, id: \.self) { mode in
                    Label(mode.label, systemImage: icon(for: mode)).tag(mode)
                }
            }
        } label: {
            Icon(icon(for: engine.configuration.mode.resolved))
                .frame(width: dimensions.size.icon40, height: dimensions.size.icon40)
                .contentShape(.circle)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .disabled(engine.error != nil)
        .opacity(engine.error != nil ? Layout.disabledOpacity : 1)
    }

    var SpeedPanel: some View {
        HStack(spacing: dimensions.spacing.space12) {
            Icon("tortoise.fill")

            if engine.configuration.mode.isContinuous {
                Slider(
                    value: speedBinding,
                    in: ReaderConfiguration.Defaults.minAutoScrollSpeed...ReaderConfiguration.Defaults.maxAutoScrollSpeed,
                    step: 10
                )
            } else {
                Slider(
                    value: intervalBinding,
                    in: ReaderConfiguration.Defaults.minAutoAdvanceInterval...ReaderConfiguration.Defaults.maxAutoAdvanceInterval
                )
            }

            Icon("hare.fill")
        }
        .padding(.horizontal, dimensions.spacing.space16)
        .padding(.vertical, dimensions.spacing.space12)
        .glassEffect(surface, in: .capsule)
    }

    var modes: [Orientation] {
        [.infinite, .vertical, .leftToRight, .rightToLeft]
    }

    func icon(for mode: Orientation) -> String {
        switch mode.resolved {
        case .infinite: "arrow.down.to.line"
        case .vertical: "square.stack"
        case .leftToRight: "arrow.right"
        case .rightToLeft: "arrow.left"
        case .unknown: "arrow.right"
        }
    }

    var dimBinding: Binding<Double> {
        Binding(get: { engine.configuration.dim }, set: onDimChange)
    }

    var modeBinding: Binding<Orientation> {
        Binding(get: { engine.configuration.mode.resolved }, set: onModeChange)
    }

    var speedBinding: Binding<CGFloat> {
        Binding(get: { engine.configuration.autoScrollSpeed }, set: onSpeedChange)
    }

    var intervalBinding: Binding<TimeInterval> {
        let span = ReaderConfiguration.Defaults.minAutoAdvanceInterval
            + ReaderConfiguration.Defaults.maxAutoAdvanceInterval

        return Binding(
            get: { span - engine.configuration.autoAdvanceInterval },
            set: { onIntervalChange(span - $0) }
        )
    }
}

// MARK: - Primitives

private extension ReaderOverlay {
    func Icon(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: dimensions.size.icon16, weight: .semibold))
    }

    func Circular(
        _ name: String,
        size: CGFloat? = nil,
        action: @escaping () -> Void
    ) -> some View {
        let side = size ?? dimensions.size.control

        return Icon(name)
            .frame(width: side, height: side)
            .glassEffect(surface, in: .circle)
            .contentShape(.circle)
            .tappable(action: action)
    }

    func Action(
        _ name: String,
        action: @escaping () -> Void
    ) -> some View {
        Icon(name)
            .frame(width: dimensions.size.icon40, height: dimensions.size.icon40)
            .contentShape(.circle)
            .tappable(action: action)
    }

    func Step(_ name: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Icon(name)
            .frame(width: dimensions.size.icon32, height: dimensions.size.icon32)
            .contentShape(.circle)
            .tappable(action: action)
            .disabled(!enabled)
            .opacity(enabled ? 1 : Layout.disabledOpacity)
    }
}
