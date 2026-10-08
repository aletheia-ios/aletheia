//
//  TrackingScreen.swift
//  aletheia
//
//  Created by Angelo Carasig on 10/8/2026.
//

import AuthenticationServices
import Kingfisher
import SwiftUI

struct TrackingScreen: View {
    @Environment(\.compositor) private var compositor
    @Environment(\.dimensions) private var dimensions
    @Environment(\.webAuthenticationSession) private var session

    @State private var connecting: Tracker?
    @State private var failure: Failure?
    @State private var disconnecting: Tracker?
    @State private var pasting: Tracker?
    @State private var connects = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                SectionHeader("Trackers")

                ForEach(Tracker.allCases) { tracker in
                    Card(tracker)
                }

                Text(
                    "Finished chapters get sent to your lists. Nothing gets pulled back unless you ask."
                )
                .font(.caption)
                .foregroundStyle(.muted)
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.vertical, dimensions.spacing.space16)
            .animation(.settle, value: compositor.trackers.accounts)
            .animation(.settle, value: compositor.trackers.needingSignIn)
        }
        .navigationTitle("Tracking")
        .background {
            TimelineView(.everyMinute) { _ in
                Color.clear.navigationSubtitle(subtitle)
            }
        }
        .sensoryFeedback(.success, trigger: connects)
        .alert(
            failure?.title ?? "",
            isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })
        ) {
            Button("OK", role: .cancel) { failure = nil }
        } message: {
            Text(failure?.message ?? "")
        }
        .alert(
            "Disconnect \(disconnecting?.name ?? "")?",
            isPresented: Binding(
                get: { disconnecting != nil }, set: { if !$0 { disconnecting = nil } })
        ) {
            Button("Disconnect", role: .destructive) {
                guard let tracker = disconnecting else { return }
                Task { await compositor.trackers.signOut(tracker) }
            }
            Button("Cancel", role: .cancel) { disconnecting = nil }
        } message: {
            Text(
                "Your links stay and nothing's removed from your list. Progress won't sync until you reconnect."
            )
        }
        .sheet(item: $pasting) { tracker in
            TrackerTokenSheet(tracker: tracker) { token in
                do {
                    try await compositor.trackers.signIn(token: token, for: tracker)
                    connects += 1
                    return nil
                } catch {
                    AppLog.shared.log("tracker sign in failed - \(error)", category: .trackers)
                    return Failure(error, fallback: "Couldn't Connect")
                }
            }
        }
        .task {
            compositor.trackers.hydrate()
            compositor.trackers.refreshCounts()
            await compositor.trackers.refreshProfiles()
        }
    }

    private var subtitle: Text {
        let trackers = compositor.trackers
        let synced = trackers.accounts.keys.compactMap { trackers.summaries[$0]?.synced }.max()

        if trackers.accounts.isEmpty {
            return Text("Sign in to sync your progress")
        } else if trackers.failing > 0 {
            return Text("^[\(trackers.failing) series](inflect: true) couldn't sync")
        } else if trackers.pending > 0 {
            return Text("\(trackers.pending) series waiting to sync")
        } else if let synced {
            return Text("Last synced \(synced, format: .relative(presentation: .named))")
        } else {
            return Text("^[\(trackers.accounts.count) account](inflect: true) connected")
        }
    }

    // MARK: Row

    private func Card(_ tracker: Tracker) -> some View {
        TrackingCard(
            tracker: tracker,
            account: compositor.trackers.accounts[tracker],
            summary: compositor.trackers.summaries[tracker],
            needsSignIn: expired(tracker),
            isWaiting: compositor.trackers.strandedAccounts.contains(tracker),
            isConnecting: connecting == tracker,
            onConnect: { connect(tracker) },
            onDisconnect: { disconnecting = tracker }
        )
    }

    private func expired(_ tracker: Tracker) -> Bool {
        compositor.trackers.needingSignIn.contains(tracker)
    }

    // MARK: Connect

    private func connect(_ tracker: Tracker) {
        guard connecting == nil else { return }

        guard !tracker.usesPastedToken else {
            pasting = tracker
            return
        }

        Task {
            connecting = tracker
            defer { connecting = nil }

            do {
                let authorization = try compositor.trackers.authorization(for: tracker)
                let callback = try await session.authenticate(
                    using: authorization.url,
                    callback: .customScheme(Constants.Trackers.scheme),
                    preferredBrowserSession: nil,
                    additionalHeaderFields: [:]
                )
                try await compositor.trackers.complete(callback, with: authorization)
                connects += 1
            } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin
            {
                return
            } catch {
                AppLog.shared.log("tracker sign in failed - \(error)", category: .trackers)
                failure = Failure(error, fallback: "Couldn't Connect")
            }
        }
    }
}

// MARK: - Card

private struct TrackingCard: View {
    let tracker: Tracker
    let account: TrackerCredential?
    let summary: Compositor.Trackers.Summary?
    let needsSignIn: Bool
    let isWaiting: Bool
    let isConnecting: Bool
    var onConnect: () -> Void
    var onDisconnect: () -> Void

    @Environment(\.dimensions) private var dimensions
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Layout {
        static let rule: CGFloat = 1
        static let ruleOpacity = 0.1
        static let avatarFade = 0.25
    }

    @ScaledMetric(relativeTo: .subheadline) private var avatarSize: CGFloat = Dimensions.Size.icon32

    private enum Phase: Equatable {
        case disconnected
        case connecting
        case connected
        case needsSignIn
    }

    private var phase: Phase {
        if isConnecting {
            .connecting
        } else if account == nil {
            .disconnected
        } else if needsSignIn {
            .needsSignIn
        } else {
            .connected
        }
    }

    private var stats: TrackerStats? {
        phase == .connected ? account?.stats : nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
            HStack(spacing: dimensions.spacing.space12) {
                Image(tracker.icon)
                    .resizable()
                    .frame(width: dimensions.size.icon40, height: dimensions.size.icon40)
                    .clipShape(.rect(cornerRadius: dimensions.radius.radius8))

                VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                    Text(tracker.name)
                        .font(.headline)

                    State
                }

                Spacer(minLength: 0)

                Action
            }

            if let stats {
                Strip(stats)
                    .transition(.opacity)
            }
        }
        .padding(dimensions.spacing.space12)
        .frame(minHeight: dimensions.touchTarget)
        .background(
            Palette.surface,
            in: .rect(cornerRadius: dimensions.radius.radius12, style: .continuous)
        )
        .contextMenu {
            if phase == .needsSignIn {
                Button("Disconnect", role: .destructive, action: onDisconnect)
            }
        }
        .animation(.settle, value: phase)
        .animation(.settle, value: stats)
        .animation(.settle, value: summary)
        .animation(.settle, value: isWaiting)
    }

    @ViewBuilder
    private var State: some View {
        if let account {
            if needsSignIn {
                Text(
                    tracker == .anilist
                        ? "Signed out after a year: sign in again"
                        : "Sign in again to keep tracking"
                )
                    .font(.caption)
                    .foregroundStyle(Palette.warningText)
                    .transition(.opacity)
            } else {
                VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                    HStack(spacing: dimensions.spacing.space8) {
                        Avatar(account.avatar)
                        Text(account.username)
                            .font(.subheadline)
                            .fontWeight(.medium)
                            .lineLimit(1)
                    }
                    .foregroundStyle(.secondary)

                    Sync
                }
                .font(.caption)
                .padding(.top, dimensions.spacing.space4)
                .transition(.opacity)
            }
        } else if isWaiting {
            Text("Progress is waiting to sync")
                .font(.caption)
                .foregroundStyle(Palette.warningText)
                .transition(.opacity)
        } else {
            Text("Not connected")
                .font(.caption)
                .foregroundStyle(.muted)
                .transition(.opacity)
        }
    }

    private func Avatar(_ url: URL?) -> some View {
        ZStack {
            if let url {
                KFImage(url)
                    .resizable()
                    .placeholder { Placeholder }
                    .fade(duration: Layout.avatarFade)
                    .scaledToFill()
            } else {
                Placeholder
            }
        }
        .frame(width: avatarSize, height: avatarSize)
        .clipShape(.circle)
    }

    private var Placeholder: some View {
        Image(systemName: "person.crop.circle")
            .resizable()
            .scaledToFit()
    }

    @ViewBuilder
    private var Sync: some View {
        if let summary, summary.failing > 0 {
            Text("^[\(summary.failing) series](inflect: true) couldn't sync")
                .foregroundStyle(Palette.dangerText)
        } else if let summary, summary.pending > 0 {
            Text("\(summary.pending) series waiting to sync")
                .foregroundStyle(Palette.warningText)
        } else if let summary, summary.linked > 0, let synced = summary.synced {
            TimelineView(.everyMinute) { _ in
                Text(
                    "^[\(summary.linked) series](inflect: true) linked · synced \(synced, format: .relative(presentation: .named))"
                )
            }
            .foregroundStyle(.muted)
        } else if let summary, summary.linked > 0 {
            Text("^[\(summary.linked) series](inflect: true) linked")
                .foregroundStyle(.muted)
        } else {
            Text("No series linked yet")
                .foregroundStyle(.muted)
        }
    }

    private func Strip(_ stats: TrackerStats) -> some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
            Rectangle()
                .fill(.primary.opacity(Layout.ruleOpacity))
                .frame(height: Layout.rule)

            HStack(spacing: dimensions.spacing.space24) {
                if let series = stats.series {
                    Figure(series.formatted(), label: "Series")
                }
                if let chapters = stats.chapters {
                    Figure(chapters.formatted(), label: "Chapters")
                }
                if let mean = stats.meanScore, let format = account?.scoreFormat {
                    Figure(meanLabel(mean, in: format), label: "Mean Score")
                }
            }
        }
        .padding(.leading, dimensions.size.icon40 + dimensions.spacing.space12)
    }

    private func meanLabel(_ mean: Double, in format: ScoreFormat) -> String {
        let decimal = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(1))
        return switch format {
        case .point100: Int(mean.rounded()).formatted()
        case .point10Decimal, .point10: (mean / 10).formatted(decimal)
        case .point5: (mean / 20).formatted(decimal)
        case .point3: format.label(for: Int(mean.rounded()))
        }
    }

    private func Figure(_ value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
            Text(value)
                .font(.headline)
                .monospacedDigit()
                .contentTransition(.numericText())

            Text(label)
                .font(.caption)
                .foregroundStyle(.muted)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var Action: some View {
        if isConnecting {
            Glyph("progress.indicator")
                .symbolEffect(.rotate, options: .repeat(.continuous), isActive: !reduceMotion)
                .transition(.opacity)
        } else if phase == .needsSignIn {
            Pill("Sign In")
                .transition(.opacity)
        } else if account != nil {
            Menu {
                if let account, let url = tracker.profile(for: account.username) {
                    Link("View on \(tracker.name)", destination: url)
                }
                Button("Sign In Again", action: onConnect)
                Button("Disconnect", role: .destructive, action: onDisconnect)
            } label: {
                Glyph("ellipsis")
                    .contentShape(.rect)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .transition(.opacity)
        } else {
            Pill("Connect")
                .transition(.opacity)
        }
    }

    private func Pill(_ label: String) -> some View {
        Text(label)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Palette.brandText)
            .padding(.horizontal, dimensions.spacing.space12)
            .padding(.vertical, dimensions.spacing.space8)
            .background(Palette.Tone.brand.subtle, in: .capsule)
            .frame(minHeight: dimensions.touchTarget)
            .contentShape(.rect)
            .tappable(action: onConnect)
            .accessibilityLabel("\(label) \(tracker.name)")
    }

    private func Glyph(_ name: String) -> some View {
        Image(systemName: name)
            .font(.body)
            .foregroundStyle(.secondary)
            .frame(width: dimensions.touchTarget, height: dimensions.touchTarget)
            .contentTransition(.symbolEffect(.replace))
    }
}
