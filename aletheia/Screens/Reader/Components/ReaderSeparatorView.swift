//
//  ReaderSeparatorView.swift
//  aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import SwiftUI

struct ReaderSeparatorView: View {
    let model: ReaderSeparatorModel
    var onRetry: () -> Void
    var onRetryTracker: (String) -> Void = { _ in }
    var onComplete: () -> Void = {}
    var onExplainGap: (ReaderSeparatorModel.Gap) -> Void = { _ in }

    @Environment(\.dimensions) private var dimensions
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorSchemeContrast) private var contrast

    private enum Layout {
        static let ruleWidth: CGFloat = 64
        static let ruleHeight: CGFloat = 1
        static let ruleHeightContrast: CGFloat = 2
        static let gapTarget: CGFloat = 44
        static let dotSize: CGFloat = 5
        static let eventBadge: CGFloat = 18
        static let trackerIcon: CGFloat = 18
        static let trackerIconRadius: CGFloat = 4
        static let trackerIsland: CGFloat = 240
    }

    private var category: UIContentSizeCategory { .init(dynamicTypeSize) }

    private func slot(_ value: CGFloat) -> CGFloat {
        ReaderSeparatorModel.Metrics.scaled(value, category)
    }

    var body: some View {
        VStack(spacing: ReaderSeparatorModel.Metrics.spacing) {
            if let terminal = model.terminal {
                VStack(spacing: ReaderSeparatorModel.Metrics.group) {
                    Terminal(terminal)

                    if !model.trackers.isEmpty, model.crossed {
                        Trackers
                    }
                }
                .frame(height: model.behind(for: category))

                Rule
            }

            VStack(spacing: ReaderSeparatorModel.Metrics.group) {
                Destination

                if let continuity = model.continuity, !continuity.isEmpty {
                    Continuity(continuity)
                }
            }

            Action
        }
        .padding(.vertical, ReaderSeparatorModel.Metrics.padding)
        .padding(.horizontal, dimensions.spacing.space24)
        .frame(maxWidth: .infinity)
        .multilineTextAlignment(.center)
    }
}

// MARK: - Slots

extension ReaderSeparatorView {
    fileprivate func Terminal(_ terminal: ReaderSeparatorModel.Terminal) -> some View {
        VStack(spacing: dimensions.spacing.space2) {
            Text(model.direction == .forward ? "Finished" : "Back to")
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack(spacing: dimensions.spacing.space8) {
                Text("Chapter \(terminal.number.formatted())")
                    .font(.headline)

                EventBadge
            }
        }
        .frame(height: slot(ReaderSeparatorModel.Metrics.terminal))
    }

    @ViewBuilder
    fileprivate var EventBadge: some View {
        if model.crossed, let event = model.event {
            Group {
                switch event {
                case .recording:
                    Image(systemName: "progress.indicator")
                        .symbolEffect(
                            .rotate, options: .repeat(.continuous), isActive: !reduceMotion
                        )
                        .transition(reduceMotion ? .opacity : AnyTransition(.symbolEffect(.drawOn)))

                case .recorded:
                    Image(systemName: "checkmark")
                        .fontWeight(.semibold)
                        .transition(reduceMotion ? .opacity : AnyTransition(.symbolEffect(.drawOn)))
                }
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .frame(width: Layout.eventBadge, height: Layout.eventBadge)
            .animation(.settle, value: event)
            .accessibilityLabel(event == .recorded ? "Chapter recorded" : "Recording chapter")
        }
    }

    fileprivate var Trackers: some View {
        VStack(spacing: ReaderSeparatorModel.Metrics.trackerGap) {
            ForEach(model.trackers) { tracker in
                TrackerRow(tracker)
            }
        }
        .frame(maxWidth: Layout.trackerIsland)
        .animation(.settle, value: model.trackers)
    }

    @ViewBuilder
    fileprivate func TrackerRow(_ tracker: ReaderSeparatorModel.Tracker) -> some View {
        if tracker.state.isRetryable {
            TrackerContent(tracker)
                .tappable { onRetryTracker(tracker.id) }
        } else {
            TrackerContent(tracker)
        }
    }

    fileprivate func TrackerContent(_ tracker: ReaderSeparatorModel.Tracker) -> some View {
        HStack(spacing: dimensions.spacing.space8) {
            if let icon = tracker.icon {
                Image(icon)
                    .resizable()
                    .scaledToFit()
                    .frame(width: Layout.trackerIcon, height: Layout.trackerIcon)
                    .clipShape(.rect(cornerRadius: Layout.trackerIconRadius))
            }

            Text(tracker.name)
                .font(.caption)
                .foregroundStyle(.secondary)

            Spacer(minLength: dimensions.spacing.space12)

            HStack(spacing: dimensions.spacing.space4) {
                TrackerState(tracker.state)

                Text(tracker.state.label)
                    .font(.caption2)
                    .lineLimit(1)
            }
            .foregroundStyle(tracker.state.tint)
        }
        .frame(height: slot(ReaderSeparatorModel.Metrics.trackerRow))
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tracker.name)
        .accessibilityValue(tracker.state.label)
        .accessibilityHint(tracker.state.isRetryable ? "Try syncing again" : "")
    }

    @ViewBuilder
    fileprivate func TrackerState(_ state: ReaderSeparatorModel.Tracker.State) -> some View {
        Group {
            switch state {
            case .queued:
                Image(systemName: "clock")
                    .transition(reduceMotion ? .opacity : AnyTransition(.symbolEffect(.drawOn)))

            case .loading:
                Image(systemName: "progress.indicator")
                    .symbolEffect(.rotate, options: .repeat(.continuous), isActive: !reduceMotion)
                    .transition(reduceMotion ? .opacity : AnyTransition(.symbolEffect(.drawOn)))

            case .tracked:
                Image(systemName: "checkmark")
                    .fontWeight(.semibold)
                    .transition(reduceMotion ? .opacity : AnyTransition(.symbolEffect(.drawOn)))

            case .skipped:
                Image(systemName: "minus.circle")
                    .transition(reduceMotion ? .opacity : AnyTransition(.symbolEffect(.drawOn)))

            case .paused:
                Image(systemName: "eye.slash")
                    .transition(reduceMotion ? .opacity : AnyTransition(.symbolEffect(.drawOn)))

            case .errored:
                Image(systemName: "arrow.clockwise")
                    .fontWeight(.semibold)
                    .transition(reduceMotion ? .opacity : AnyTransition(.symbolEffect(.drawOn)))

            case .signedOut:
                Image(systemName: "person.crop.circle.dashed")
                    .transition(reduceMotion ? .opacity : AnyTransition(.symbolEffect(.drawOn)))
            }
        }
        .font(.caption2)
    }

    fileprivate func Continuity(_ continuity: ReaderSeparatorModel.Continuity) -> some View {
        HStack(spacing: dimensions.spacing.space4) {
            Image(systemName: "arrow.triangle.swap")
                .font(.caption2)

            Text(continuity.summary)
                .font(.caption2)
                .lineLimit(1)
        }
        .foregroundStyle(.tertiary)
        .frame(height: slot(ReaderSeparatorModel.Metrics.continuity))
    }

    fileprivate var ruleStyle: HierarchicalShapeStyle {
        contrast == .increased ? .secondary : .tertiary
    }

    fileprivate var ruleHeight: CGFloat {
        contrast == .increased ? Layout.ruleHeightContrast : Layout.ruleHeight
    }

    fileprivate var Rule: some View {
        HStack(spacing: dimensions.spacing.space8) {
            Capsule()
                .fill(ruleStyle)
                .frame(width: Layout.ruleWidth, height: ruleHeight)

            if let gap = model.gap {
                Text(gap.summary)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, dimensions.spacing.space8)
                    .frame(minHeight: Layout.gapTarget)
                    .contentShape(.rect)
                    .tappable { onExplainGap(gap) }
                    .accessibilityLabel(gap.spoken)
                    .accessibilityHint("Explains why these chapters are not here")
            } else {
                Circle()
                    .fill(ruleStyle)
                    .frame(width: Layout.dotSize, height: Layout.dotSize)
            }

            Capsule()
                .fill(ruleStyle)
                .frame(width: Layout.ruleWidth, height: ruleHeight)
        }
        .frame(height: ReaderSeparatorModel.Metrics.rule)
    }

    @ViewBuilder
    fileprivate var Destination: some View {
        switch model.destination {
        case .chapter(let number, let title):
            VStack(spacing: dimensions.spacing.space2) {
                Text(model.direction == .forward ? "Up next" : "Coming from")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Text("Chapter \(number.formatted())")
                    .font(.title3)
                    .fontWeight(.semibold)

                if !title.isEmpty, title != "Chapter \(number.formatted())" {
                    Text(title)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(height: slot(ReaderSeparatorModel.Metrics.destination))

        case .loading(let number):
            VStack(spacing: dimensions.spacing.space8) {
                ProgressView()

                Text(number.map { "Loading Chapter \($0.formatted())" } ?? "Loading chapter")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(height: slot(ReaderSeparatorModel.Metrics.destination))

        case .failed(let error):
            VStack(spacing: dimensions.spacing.space2) {
                Text(error.errorDescription ?? "Couldn't Load Chapter")
                    .font(.headline)

                Text(error.failureReason ?? "")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            .frame(height: slot(ReaderSeparatorModel.Metrics.destination))

        case .caughtUp:
            VStack(spacing: dimensions.spacing.space2) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.title3)
                    .foregroundStyle(Palette.successText)

                Text("You're all caught up")
                    .font(.subheadline)
                    .fontWeight(.medium)
            }
            .frame(height: slot(ReaderSeparatorModel.Metrics.destination))

        case .startOfSeries:
            VStack(spacing: dimensions.spacing.space2) {
                Image(systemName: "book.closed.fill")
                    .font(.title3)
                    .foregroundStyle(.secondary)

                Text("Start of series")
                    .font(.subheadline)
                    .fontWeight(.medium)
            }
            .frame(height: slot(ReaderSeparatorModel.Metrics.destination))
        }
    }

    @ViewBuilder
    fileprivate var Action: some View {
        Group {
            switch model.action {
            case .retry:
                Button("Try Again", action: onRetry)
                    .buttonStyle(.glassProminent)

            case .complete:
                Label("Mark as Completed", systemImage: "checkmark.seal")
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(Palette.brand)
                    .contentShape(.rect)
                    .tappable(action: onComplete)

            case nil:
                EmptyView()
            }
        }
        .frame(height: slot(ReaderSeparatorModel.Metrics.action))
    }
}

// MARK: - Copy

extension ReaderSeparatorModel.Continuity {
    fileprivate var summary: String {
        [source, scanlator, language]
            .compactMap { $0 }
            .joined(separator: " · ")
    }
}

extension ReaderSeparatorModel.Tracker.State {
    fileprivate var label: String {
        switch self {
        case .queued: "Queued"
        case .loading: "Syncing"
        case .tracked: "Synced"
        case .skipped: "Skipped"
        case .paused: "Paused"
        case .errored(let reason): reason
        case .signedOut: "Signed out"
        }
    }

    fileprivate var tint: Color {
        switch self {
        case .queued, .loading, .tracked: Palette.muted
        case .skipped: Palette.muted
        case .paused: Palette.privacy
        case .errored, .signedOut: Palette.warningText
        }
    }

    fileprivate var isRetryable: Bool {
        if case .errored = self { true } else { false }
    }
}

extension ReaderSeparatorModel.Gap {
    fileprivate var summary: String {
        count == 1
            ? "\(from.formatted()) unavailable"
            : "\(from.formatted())-\(to.formatted()) unavailable"
    }

    fileprivate var spoken: String {
        count == 1
            ? "Chapter \(from.formatted()) unavailable"
            : "Chapters \(from.formatted()) to \(to.formatted()) unavailable"
    }
}
