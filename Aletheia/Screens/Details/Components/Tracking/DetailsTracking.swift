//
//  DetailsTracking.swift
//  Aletheia
//
//  Created by Angelo Carasig on 10/8/2026.
//

import SwiftUI

struct DetailsTracking: View {
    let accounts: [Tracker]
    let links: [Link]
    let localProgress: Int
    var showsHeader: Bool = true
    var enabled: Bool = true
    var needingSignIn: Set<Tracker> = []
    let syncing: Set<Tracker>
    var onLink: (Tracker) -> Void
    var onOpen: (Link) -> Void
    var onConnect: () -> Void
    var onRetry: (Link) -> Void = { _ in }
    var onCatchUp: (Int) -> Void = { _ in }
    var onPushLocal: () -> Void = {}
    var reconciles: Bool = true
    var matches: [Tracker: DetailsComposer.Tracking.Match] = [:]
    var linking: Set<Tracker> = []
    var onAutoLink: (Tracker, TrackerCandidate) -> Void = { _, _ in }

    @Environment(\.dimensions) private var dimensions
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var confirming: TrackerReconcile?

    private enum Layout {
        static let tile: CGFloat = 44
        static let fillOpacity: Double = 0.05
        static let settle: Animation = .smooth(duration: 0.3)
        static let disabledOpacity: Double = 0.4
        static let skeletonWidth: CGFloat = 140
        static let skeletonHeight: CGFloat = 10
        static let skeletonOpacity: Double = 0.1
        static let coverWidth: CGFloat = 30
        static let coverHeight: CGFloat = 44
        static var coverTarget: CGSize { CGSize(width: coverWidth, height: coverHeight) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space16) {
            if showsHeader {
                SectionHeader("Tracking")
            }

            if services.isEmpty {
                Empty
            } else {
                Disagreement

                VStack(spacing: dimensions.spacing.space16) {
                    ForEach(services) { tracker in
                        Row(tracker)
                    }
                }
            }

            if !enabled {
                Text("Add this to your library to track it.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .opacity(enabled ? 1 : Layout.disabledOpacity)
        .disabled(!enabled)
        .animation(Layout.settle, value: enabled)
        .animation(Layout.settle, value: links)
        .animation(Layout.settle, value: accounts)
        .animation(Layout.settle, value: reconcile)
        .animation(Layout.settle, value: localProgress)
        .trackerReconcile(
            $confirming,
            subject: links.count == 1 ? pushSubject : "Your Trackers",
            onCatchUp: onCatchUp,
            onPushLocal: onPushLocal
        )
    }

    // MARK: Disagreement

    @ViewBuilder
    private var Disagreement: some View {
        if let reconcile = reconcile {
            Group {
                switch reconcile {
                case .pull(let chapter):
                    if let only = links.first, links.count == 1 {
                        Banner(
                            "\(only.tracker.name) is at chapter \(chapter)",
                            message: "Mark chapters up to \(chapter) as read here",
                            systemImage: "icloud.and.arrow.down",
                            tone: .brand,
                            action: { confirming = reconcile }
                        )
                    } else {
                        Banner(
                            "Your trackers are at chapter \(chapter)",
                            message: "Mark chapters up to \(chapter) as read here",
                            systemImage: "icloud.and.arrow.down",
                            tone: .brand,
                            action: { confirming = reconcile }
                        )
                    }
                case .push(let chapter):
                    Banner(
                        "You're at chapter \(chapter) here",
                        message: "Update \(pushSubject) to match",
                        systemImage: "icloud.and.arrow.up",
                        tone: .brand,
                        action: { confirming = reconcile }
                    )
                }
            }
            .transition(.scale(scale: 0.94, anchor: .top).combined(with: .opacity))
        }
    }

    private var reconcile: TrackerReconcile? {
        guard reconciles else { return nil }
        return DetailsComposer.Tracking.reconcile(
            links: links, local: localProgress, syncing: syncing)
    }

    private var pushSubject: String {
        links.count == 1 ? (links.first?.tracker.name ?? "your trackers") : "your trackers"
    }

    private var services: [Tracker] {
        let linked = Set(links.map(\.tracker))
        return Tracker.allCases.filter { accounts.contains($0) || linked.contains($0) }
    }

    private func unavailable(_ tracker: Tracker) -> Bool {
        !accounts.contains(tracker) || needingSignIn.contains(tracker)
    }

    private var Empty: some View {
        HStack(spacing: dimensions.spacing.space12) {
            Text("Connect an account to sync your reading progress to your lists.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)

            Text("Connect")
                .font(.subheadline)
                .fontWeight(.semibold)
                .foregroundStyle(.primary)
                .padding(.horizontal, dimensions.spacing.space16)
                .frame(height: dimensions.touchTarget)
                .glassEffect(.regular.interactive(), in: .capsule)
                .contentShape(.capsule)
                .tappable(action: onConnect)
        }
        .padding(dimensions.spacing.space12)
        .background(
            .primary.opacity(Layout.fillOpacity),
            in: .rect(cornerRadius: dimensions.radius.radius12, style: .continuous)
        )
    }

    // MARK: Row

    @ViewBuilder
    private func Row(_ tracker: Tracker) -> some View {
        let link = links.first { $0.tracker == tracker }

        if let link {
            Content(tracker, link: link)
                .contentShape(.rect)
                .tappable { onOpen(link) }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("tracking.\(tracker.rawValue)")
                .accessibilityHint("Opens tracking options")
        } else {
            Content(tracker, link: nil)
                .animation(Layout.settle, value: matches[tracker])
        }
    }

    private func match(_ tracker: Tracker, link: Link?) -> DetailsComposer.Tracking.Match? {
        guard link == nil, !unavailable(tracker) else { return nil }
        return matches[tracker]
    }

    private func Content(_ tracker: Tracker, link: Link?) -> some View {
        HStack(spacing: dimensions.spacing.space12) {
            Tile(tracker)

            if let match = match(tracker, link: link) {
                Cover(match)
            }

            Details(tracker, link: link)

            Spacer(minLength: 0)

            Trailing(tracker, link: link)
        }
    }

    @ViewBuilder
    private func Cover(_ match: DetailsComposer.Tracking.Match) -> some View {
        switch match {
        case .searching:
            CoverFrame { EmptyView() }
                .shimmer()

        case .found(let candidate):
            if let cover = candidate.cover {
                CoverImage(url: cover, decode: .fill(Layout.coverTarget))
                    .frame(width: Layout.coverWidth, height: Layout.coverHeight)
                    .clipShape(.rect(cornerRadius: dimensions.radius.radius8))
            } else {
                CoverFrame { EmptyView() }
            }

        case .unmatched:
            EmptyView()
        }
    }

    private func CoverFrame<Artwork: View>(@ViewBuilder _ artwork: () -> Artwork) -> some View {
        RoundedRectangle(cornerRadius: dimensions.radius.radius8)
            .fill(.primary.opacity(Layout.skeletonOpacity))
            .frame(width: Layout.coverWidth, height: Layout.coverHeight)
            .overlay { artwork() }
            .clipShape(.rect(cornerRadius: dimensions.radius.radius8))
    }

    private func Tile(_ tracker: Tracker) -> some View {
        Image(tracker.icon)
            .resizable()
            .scaledToFit()
            .frame(width: Layout.tile, height: Layout.tile)
            .clipShape(.rect(cornerRadius: dimensions.radius.radius12))
    }

    @ViewBuilder
    private func Details(_ tracker: Tracker, link: Link?) -> some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
            HStack(alignment: .firstTextBaseline, spacing: dimensions.spacing.space8) {
                Text(name(tracker, link: link))
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .lineLimit(1)

                State(tracker, link: link)
            }

            Subtitle(tracker, link: link)

            if let link, unavailable(tracker) || link.failing {
                Trouble(tracker, link: link)
            }
        }
    }

    @ViewBuilder
    private func State(_ tracker: Tracker, link: Link?) -> some View {
        if link != nil, unavailable(tracker) || link?.failing == true {
            Badge(text: "NOT SYNCING", tone: .warning, size: .compact)
        } else if let status = link?.status {
            Badge(text: status.label.uppercased(), tone: status.tone, size: .compact)
        }
    }

    @ViewBuilder
    private func Subtitle(_ tracker: Tracker, link: Link?) -> some View {
        Group {
            if let link {
                if link.behind(localProgress) {
                    Text("\(localProgress) here · \(link.progress) on \(tracker.name)")
                } else if let synced = link.synced {
                    LiveRelative(date: synced) { relative in
                        Text("\(link.summary) · synced \(relative)")
                            .contentTransition(.numericText())
                            .animation(.default, value: relative)
                    }
                } else {
                    Text(link.summary)
                }
            } else if unavailable(tracker) {
                Text("Sign in again to keep tracking")
            } else if let match = match(tracker, link: link) {
                switch match {
                case .searching:
                    Capsule()
                        .fill(.primary.opacity(Layout.skeletonOpacity))
                        .frame(width: Layout.skeletonWidth, height: Layout.skeletonHeight)
                        .shimmer()
                        .accessibilityLabel("Searching \(tracker.name)")

                case .found(let candidate):
                    Text(facts(for: candidate))

                case .unmatched(let count) where count > 0:
                    Text("^[\(count) possible match](inflect: true)")

                case .unmatched:
                    Text("No matches found")
                }
            } else {
                Text("Not linked")
            }
        }
        .font(.caption2)
        .foregroundStyle(subtitleTint(tracker, link: link))
        .lineLimit(1)
    }

    private func subtitleTint(_ tracker: Tracker, link: Link?) -> AnyShapeStyle {
        if unavailable(tracker) && link == nil {
            AnyShapeStyle(.warningText)
        } else {
            AnyShapeStyle(.muted)
        }
    }

    @ViewBuilder
    private func Trouble(_ tracker: Tracker, link: Link) -> some View {
        if let reason = reason(tracker, link: link) {
            Group {
                if link.attemptedDate > .distantPast {
                    LiveRelative(date: link.attemptedDate) { relative in
                        Text(
                            reason.hasSuffix(".")
                                ? "\(reason) Last tried \(relative)."
                                : "\(reason). Last tried \(relative)."
                        )
                    }
                } else {
                    Text(reason)
                }
            }
            .font(.caption2)
            .foregroundStyle(.warningText)
            .lineLimit(2)
        }
    }

    private func reason(_ tracker: Tracker, link: Link) -> String? {
        if unavailable(tracker) { return "Sign in again to keep tracking." }
        return link.failureReason
    }

    @ViewBuilder
    private func Trailing(_ tracker: Tracker, link: Link?) -> some View {
        if unavailable(tracker) {
            Glyph(for: tracker, link: link)
                .glassEffect(.regular.interactive(), in: .circle)
                .contentShape(.circle)
                .tappable(action: onConnect)
                .accessibilityLabel("Sign in to \(tracker.name) again")
        } else if let link, link.failing, !syncing.contains(tracker) {
            Glyph(for: tracker, link: link)
                .glassEffect(.regular.interactive(), in: .circle)
                .contentShape(.circle)
                .tappable { onRetry(link) }
                .accessibilityLabel("Retry syncing to \(tracker.name)")
        } else if case .searching? = match(tracker, link: link) {
            Searching(tracker)
        } else if case .found(let candidate)? = match(tracker, link: link),
            !syncing.contains(tracker)
        {
            HStack(spacing: dimensions.spacing.space8) {
                Circular("link", busy: linking.contains(tracker)) {
                    onAutoLink(tracker, candidate)
                }
                .accessibilityLabel("Link \(candidate.title) on \(tracker.name)")

                Circular("magnifyingglass") { onLink(tracker) }
                    .accessibilityLabel("Search \(tracker.name) for another entry")
            }
            .disabled(linking.contains(tracker))
            .transition(.opacity)
        } else if link == nil, !syncing.contains(tracker) {
            Glyph(for: tracker, link: nil)
                .glassEffect(.regular.interactive(), in: .circle)
                .contentShape(.circle)
                .tappable { onLink(tracker) }
                .accessibilityLabel("Link to \(tracker.name)")
                .transition(.opacity)
        } else {
            Glyph(for: tracker, link: link)
                .accessibilityHidden(true)
        }
    }

    private func Searching(_ tracker: Tracker) -> some View {
        Image(systemName: "progress.indicator")
            .font(.footnote)
            .foregroundStyle(.secondary)
            .symbolEffect(.rotate, options: .repeat(.continuous), isActive: !reduceMotion)
            .frame(width: dimensions.touchTarget, height: dimensions.touchTarget)
            .transition(.opacity)
            .accessibilityLabel("Searching \(tracker.name)")
    }

    private func Glyph(for tracker: Tracker, link: Link?) -> some View {
        ZStack {
            if syncing.contains(tracker) {
                Spinner()
                    .transition(reduceMotion ? .opacity : AnyTransition(.symbolEffect(.drawOn)))
            } else {
                Image(systemName: glyph(for: tracker, link: link))
                    .contentTransition(.symbolEffect(.replace))
                    .transition(reduceMotion ? .opacity : AnyTransition(.symbolEffect(.drawOn)))
            }
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .frame(width: dimensions.touchTarget, height: dimensions.touchTarget)
        .animation(.settle, value: syncing)
    }

    private func Circular(
        _ symbol: String,
        busy: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        ZStack {
            if busy {
                Spinner()
            } else {
                Image(systemName: symbol)
            }
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .frame(width: Layout.tile, height: Layout.tile)
        .glassEffect(.regular.interactive(), in: .circle)
        .contentShape(.circle)
        .tappable(action: action)
    }

    private func name(_ tracker: Tracker, link: Link?) -> String {
        if let link { return link.remoteTitle }
        if case .found(let candidate)? = match(tracker, link: link) { return candidate.title }
        return tracker.name
    }

    private func facts(for candidate: TrackerCandidate) -> String {
        var parts: [String] = []
        if let year = candidate.year { parts.append(String(year)) }
        if let total = candidate.totalChapters, total > 0 {
            parts.append(total == 1 ? "1 chapter" : "\(total) chapters")
        }
        return parts.isEmpty ? "Match found" : parts.joined(separator: " · ")
    }

    private func glyph(for tracker: Tracker, link: Link?) -> String {
        if unavailable(tracker) { return "person.crop.circle.badge.exclamationmark" }
        if link?.failing == true { return "arrow.clockwise" }
        return link == nil ? "link" : "chevron.right"
    }
}

// MARK: - Link

extension DetailsTracking {
    typealias Link = DetailsComposer.Tracking.Link
}
