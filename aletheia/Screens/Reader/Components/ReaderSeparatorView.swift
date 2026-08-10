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

                    if !model.trackers.isEmpty, model.direction == .forward {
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

private extension ReaderSeparatorView {
    func Terminal(_ terminal: ReaderSeparatorModel.Terminal) -> some View {
        VStack(spacing: dimensions.spacing.space2) {
            Text(model.direction == .forward ? "Finished" : "Returning from")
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
    var EventBadge: some View {
        if model.direction == .forward, let event = model.event {
            Group {
                switch event {
                case .recording:
                    Image(systemName: "progress.indicator")
                        .symbolEffect(.rotate, options: .repeat(.continuous), isActive: !reduceMotion)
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

    var Trackers: some View {
        VStack(spacing: ReaderSeparatorModel.Metrics.trackerGap) {
            ForEach(model.trackers) { tracker in
                TrackerRow(tracker)
            }
        }
        .frame(maxWidth: Layout.trackerIsland)
        .animation(.settle, value: model.trackers)
    }

    func TrackerRow(_ tracker: ReaderSeparatorModel.Tracker) -> some View {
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
            }
            .foregroundStyle(tracker.state.tint)
        }
        .frame(height: slot(ReaderSeparatorModel.Metrics.trackerRow))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tracker.name)
        .accessibilityValue(tracker.state.label)
    }

    @ViewBuilder
    func TrackerState(_ state: ReaderSeparatorModel.Tracker.State) -> some View {
        Group {
            switch state {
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

            case .errored:
                Image(systemName: "exclamationmark.triangle")
                    .transition(reduceMotion ? .opacity : AnyTransition(.symbolEffect(.drawOn)))
            }
        }
        .font(.caption2)
    }

    func Continuity(_ continuity: ReaderSeparatorModel.Continuity) -> some View {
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


    var ruleStyle: HierarchicalShapeStyle {
        contrast == .increased ? .secondary : .tertiary
    }

    var ruleHeight: CGFloat {
        contrast == .increased ? Layout.ruleHeightContrast : Layout.ruleHeight
    }

    var Rule: some View {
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
    var Destination: some View {
        switch model.destination {
        case let .chapter(number, title):
            VStack(spacing: dimensions.spacing.space2) {
                Text(model.direction == .forward ? "Up next" : "Back to")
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

        case let .loading(number):
            VStack(spacing: dimensions.spacing.space8) {
                ProgressView()

                Text(number.map { "Loading Chapter \($0.formatted())" } ?? "Loading chapter")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(height: slot(ReaderSeparatorModel.Metrics.destination))

        case let .failed(error):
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
    var Action: some View {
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

private extension ReaderSeparatorModel.Continuity {
    var summary: String {
        [source, scanlator, language]
            .compactMap { $0 }
            .joined(separator: " · ")
    }
}

private extension ReaderSeparatorModel.Tracker.State {
    var label: String {
        switch self {
        case .loading: "Syncing"
        case .tracked: "Synced"
        case .skipped: "Skipped"
        case .errored: "Failed"
        }
    }

    var tint: Color {
        switch self {
        case .loading, .tracked: Palette.muted
        case .skipped: Palette.muted
        case .errored: Palette.warningText
        }
    }
}

private extension ReaderSeparatorModel.Gap {
    var summary: String {
        count == 1
            ? "\(from.formatted()) unavailable"
            : "\(from.formatted())-\(to.formatted()) unavailable"
    }

    var spoken: String {
        count == 1
            ? "Chapter \(from.formatted()) unavailable"
            : "Chapters \(from.formatted()) to \(to.formatted()) unavailable"
    }
}

// MARK: - Previews

private extension ReaderSeparatorModel {
    static func sample(
        _ destination: Destination = .chapter(number: 45, title: "Aftermath"),
        direction: ReadingDirection = .forward,
        boundary: ReaderBoundary = .after(1),
        terminal: Terminal? = .init(number: 44, title: "The Gathering Storm"),
        continuity: Continuity? = nil,
        gap: Gap? = nil,
        event: EventStatus? = nil,
        completable: Bool = false,
        trackers: [Tracker] = []
    ) -> Self {
        .init(
            boundary: boundary,
            direction: direction,
            terminal: terminal,
            continuity: continuity,
            gap: gap,
            destination: destination,
            event: event,
            completable: completable,
            trackers: trackers
        )
    }

    static let linked: [Tracker] = [
        .init(id: "anilist", name: "AniList", icon: "AniList", state: .tracked),
        .init(id: "mal", name: "MyAnimeList", icon: "MyAnimeList", state: .tracked)
    ]
}

private struct Specimen: View {
    let title: String
    let model: ReaderSeparatorModel
    var onComplete: () -> Void = {}
    var onExplainGap: (ReaderSeparatorModel.Gap) -> Void = { _ in }

    var body: some View {
        VStack(spacing: 0) {
            Text(title.uppercased())
                .font(.caption2)
                .fontWeight(.semibold)
                .foregroundStyle(.tertiary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)

            ReaderSeparatorView(model: model, onRetry: {}, onComplete: onComplete)

            Text(verbatim: "\(Int(model.height))pt")
                .font(.caption2)
                .foregroundStyle(.quaternary)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.horizontal, 16)

            Divider()
        }
    }
}

private struct Sheet<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                content()
            }
            .padding(.vertical, 24)
        }
        .background(.canvas)
    }
}

#Preview("Travel") {
    Sheet {
        Specimen(title: "Forward", model: .sample())
        Specimen(
            title: "Backward",
            model: .sample(
                .chapter(number: 44, title: "The Gathering Storm"),
                direction: .backward,
                terminal: .init(number: 45, title: "Aftermath")
            )
        )
    }
}

#Preview("Destination") {
    Sheet {
        Specimen(title: "Up next", model: .sample())
        Specimen(title: "Loading", model: .sample(.loading(number: 45)))
        Specimen(title: "Failed - retryable", model: .sample(.failed(.offline(2))))
        Specimen(title: "Caught up", model: .sample(.caughtUp))
        Specimen(
            title: "Start of series",
            model: .sample(.startOfSeries, direction: .backward, boundary: .start, terminal: nil)
        )
    }
}

#Preview("Chapter event") {
    Sheet {
        Specimen(title: "Recording", model: .sample(event: .recording))
        Specimen(title: "Recorded", model: .sample(event: .recorded))
    }
}

#Preview("Chapter event - live") {
    @Previewable @State var event: ReaderSeparatorModel.EventStatus?

    Sheet {
        Specimen(title: "Recording → recorded", model: .sample(event: event))
    }
    .task {
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(1))
            event = .recording
            try? await Task.sleep(for: .seconds(1.5))
            event = .recorded
            try? await Task.sleep(for: .seconds(2))
            event = nil
        }
    }
}

#Preview("Gap") {
    Sheet {
        Specimen(title: "No gap", model: .sample())
        Specimen(
            title: "One chapter",
            model: .sample(.chapter(number: 46, title: "Aftermath"), gap: .init(from: 45, to: 45, count: 1))
        )
        Specimen(
            title: "Short range",
            model: .sample(.chapter(number: 50, title: "Return"), gap: .init(from: 45, to: 49, count: 5))
        )
        Specimen(
            title: "Long range, four figures",
            model: .sample(.chapter(number: 1240, title: ""), gap: .init(from: 1102, to: 1239, count: 138))
        )
        Specimen(
            title: "With continuity",
            model: .sample(
                .chapter(number: 50, title: "Return"),
                continuity: .init(source: "MangaDex", scanlator: "Asura Scans", language: "EN"),
                gap: .init(from: 45, to: 49, count: 5)
            )
        )
        Specimen(
            title: "Gap into the ending",
            model: .sample(.caughtUp, gap: .init(from: 45, to: 49, count: 5), completable: true)
        )
    }
}

#Preview("Trackers") {
    Sheet {
        Specimen(
            title: "Every state",
            model: .sample(
                event: .recorded,
                trackers: [
                    .init(id: "a", name: "AniList", icon: "AniList", state: .loading),
                    .init(id: "b", name: "MyAnimeList", icon: "MyAnimeList", state: .tracked),
                    .init(id: "c", name: "Kitsu", state: .skipped),
                    .init(id: "d", name: "MangaUpdates", state: .errored)
                ]
            )
        )
        Specimen(
            title: "Backward - no push",
            model: .sample(
                .chapter(number: 44, title: "The Gathering Storm"),
                direction: .backward,
                terminal: .init(number: 45, title: "Aftermath"),
                trackers: ReaderSeparatorModel.linked
            )
        )
    }
}

#Preview("Ending") {
    Sheet {
        Specimen(title: "Offered", model: .sample(.caughtUp, completable: true))
        Specimen(title: "Already completed", model: .sample(.caughtUp))
        Specimen(
            title: "With trackers",
            model: .sample(
                .caughtUp,
                event: .recorded,
                completable: true,
                trackers: ReaderSeparatorModel.linked
            )
        )
    }
}

#Preview("Ending - live") {
    @Previewable @State var completable = true

    Sheet {
        Specimen(
            title: "Tap to mark",
            model: .sample(.caughtUp, completable: completable, trackers: ReaderSeparatorModel.linked),
            onComplete: { withAnimation(.settle) { completable = false } }
        )
    }
}

#Preview("Full stack") {
    Sheet {
        Specimen(
            title: "All slots",
            model: .sample(
                .chapter(number: 50, title: "Return"),
                continuity: .init(source: "MangaDex", scanlator: "Asura Scans", language: "EN"),
                gap: .init(from: 45, to: 49, count: 5),
                event: .recorded,
                trackers: ReaderSeparatorModel.linked
            )
        )
    }
}

#Preview("Dark") {
    Sheet {
        Specimen(title: "Up next", model: .sample(event: .recorded, trackers: ReaderSeparatorModel.linked))
        Specimen(
            title: "Ending, offered",
            model: .sample(.caughtUp, completable: true, trackers: ReaderSeparatorModel.linked)
        )
        Specimen(title: "Failed", model: .sample(.failed(.offline(2))))
    }
    .environment(\.colorScheme, .dark)
}
