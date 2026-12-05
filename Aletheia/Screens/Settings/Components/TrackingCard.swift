//
//  TrackingCard.swift
//  Aletheia
//
//  Created by Angelo Carasig on 15/10/2026.
//

import Kingfisher
import SwiftUI

struct TrackingCard: View {
    let tracker: Tracker
    let account: TrackerCredential?
    let summary: Compositor.Trackers.Summary?
    let needsSignIn: Bool
    var isWaiting = false
    var isConnecting = false
    var selected: Bool? = nil
    var onConnect: () -> Void = {}
    var onDisconnect: () -> Void = {}

    @Environment(\.dimensions) private var dimensions
    @Environment(\.displayScale) private var displayScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Layout {
        static let rule: CGFloat = 1
        static let ruleOpacity = 0.1
        static let avatarFade = 0.25
        static let selectedTint = 0.3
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

                if selected == nil {
                    Action
                } else if selected == true {
                    Check
                }
            }

            if let stats {
                Strip(stats)
                    .transition(.opacity)
            }
        }
        .padding(dimensions.spacing.space12)
        .frame(minHeight: dimensions.touchTarget)
        .background(
            selected == true ? Palette.brand.opacity(Layout.selectedTint) : .clear,
            in: .rect(cornerRadius: dimensions.radius.radius12, style: .continuous)
        )
        .background(
            Palette.surface,
            in: .rect(cornerRadius: dimensions.radius.radius12, style: .continuous)
        )
        .contextMenu {
            if selected == nil, phase == .needsSignIn {
                Button("Disconnect", role: .destructive, action: onDisconnect)
            }
        }
        .accessibilityAddTraits(selected == true ? .isSelected : [])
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
                    .setProcessor(
                        CoverDownsampler(size: CGSize(width: avatarSize, height: avatarSize))
                    )
                    .scaleFactor(displayScale)
                    .backgroundDecode()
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

    private var Check: some View {
        Image(systemName: "checkmark.circle.fill")
            .font(.title3)
            .foregroundStyle(Palette.brand)
            .transition(.scale.combined(with: .opacity))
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
