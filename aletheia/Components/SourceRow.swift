//
//  SourceRow.swift
//  aletheia
//
//  Created by Angelo Carasig on 11/9/2026.
//

import SwiftUI

enum SourceRowLayout {
    static let adultTint: Double = 0.12
    static let inactiveOpacity: Double = 0.5
}

struct SourceRow<Trailing: View, Badges: View>: View {
    enum Accessory {
        case menu
        case chevron
    }

    @Environment(\.dimensions) private var dimensions
    @Environment(\.compositor) private var compositor

    let record: SourceRecord
    let source: Source?
    let state: SourceState
    var update: String?
    var pingToken: Int = 0
    var accessory: Accessory = .menu
    @ViewBuilder var menu: () -> Trailing
    @ViewBuilder var badges: () -> Badges
    var onTap: () -> Void

    @State private var ping: PingResult?

    private typealias Layout = SourceRowLayout

    private var isAdult: Bool {
        source?.descriptor.adultOnly == true
    }

    var body: some View {
        HStack(spacing: dimensions.spacing.space12) {
            Icon
            Info
            Spacer()
            Ping

            switch accessory {
            case .menu: Overflow
            case .chevron: Chevron
            }
        }
        .padding(.horizontal, dimensions.spacing.space12)
        .padding(.vertical, dimensions.spacing.space12)
        .background(
            isAdult ? Palette.danger.opacity(Layout.adultTint) : .clear,
            in: .rect(cornerRadius: dimensions.radius.radius16)
        )
        .background(
            Palette.surface, in: .rect(cornerRadius: dimensions.radius.radius16)
        )
        .opacity(state == .available || state == .obsolete ? 1 : Layout.inactiveOpacity)
        .contentShape(.rect)
        .tappable(action: onTap)
        .task(id: pingToken) {
            guard let source, !record.disabled else { return }
            let result = await source.ping(using: compositor.network)
            withAnimation(.smooth) { ping = result }
        }
    }

    @ViewBuilder
    private var Icon: some View {
        SourceIcon(
            source?.descriptor.icon, size: dimensions.size.icon40,
            cornerRadius: dimensions.radius.radius8)
    }

    private var Info: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
            HStack(spacing: dimensions.spacing.space4) {
                Text(source?.descriptor.name ?? record.name)
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .lineLimit(1)
                    .layoutPriority(1)
                    .padding(.trailing, dimensions.spacing.space4)

                if source?.descriptor.adultOnly == true {
                    AdultBadge()
                }

                if record.pinned {
                    Badge(systemImage: "pin.fill", tone: .neutral, size: .compact)
                        .fixedSize()
                        .accessibilityLabel("Pinned")
                }

                if let update {
                    Badge(text: update, systemImage: "arrow.up", tone: .brand, size: .compact)
                        .fixedSize()
                        .accessibilityLabel("Update to \(update) available")
                }

                if state.isNotable {
                    Badge(text: state.title, tone: state.tone, size: .compact)
                        .fixedSize()
                }

                badges()

                Spacer(minLength: 0)
            }

            HStack(spacing: dimensions.spacing.space8) {
                Text(source?.descriptor.baseURL.host() ?? record.baseURL.host() ?? record.slug)
                    .foregroundStyle(.secondary)

                if !record.displayedVersion.isEmpty {
                    Text(record.displayedVersion)
                        .foregroundStyle(.tertiary)
                }

                if !record.displayedHash.isEmpty {
                    Text(record.displayedHash.prefix(7))
                        .monospaced()
                        .foregroundStyle(.tertiary)
                }
            }
            .font(.caption)
            .lineLimit(1)
        }
    }

    private var Chevron: some View {
        Image(systemName: "chevron.right")
            .font(.caption)
            .foregroundStyle(.tertiary)
            .frame(width: dimensions.size.icon24, height: dimensions.size.icon24)
    }

    private var Overflow: some View {
        Menu(content: menu) {
            Image(systemName: "ellipsis")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(width: dimensions.size.icon24, height: dimensions.size.icon24)
                .frame(width: dimensions.touchTarget, height: dimensions.touchTarget)
                .contentShape(.rect)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .accessibilityLabel("More")
    }

    @ViewBuilder
    private var Ping: some View {
        if !record.disabled, let ping {
            HStack(spacing: dimensions.spacing.space4) {
                if let latency = ping.latency {
                    Text("\(latency.milliseconds)ms")
                        .font(.caption2)
                        .foregroundStyle(color(for: ping.status))
                        .contentTransition(.numericText())
                } else if case .down(let reason) = ping.status {
                    explanation(for: reason)
                        .font(.caption2)
                        .fontWeight(.medium)
                        .foregroundStyle(color(for: ping.status))
                        .lineLimit(1)
                }
                Circle()
                    .fill(color(for: ping.status))
                    .frame(width: dimensions.size.dot, height: dimensions.size.dot)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Status")
            .accessibilityValue(label(for: ping.status))
            .transition(.opacity.combined(with: .scale))
        }
    }

    private func label(for status: PingStatus) -> Text {
        switch status {
        case .healthy: Text("Responding")
        case .slow: Text("Slow")
        case .down(let reason): Text("Not responding, \(explanation(for: reason))")
        }
    }

    private func explanation(for reason: PingStatus.Reason) -> Text {
        switch reason {
        case .timedOut: Text("Timed out")
        case .offline: Text("Offline")
        case .unreachable: Text("Can't connect")
        case .challenged: Text("Verification needed")
        case .status(401), .status(403): Text("Access denied")
        case .status(404): Text("Not found")
        case .status(429): Text("Too many requests")
        case .status(500..<600): Text("Server error")
        case .status(let code): Text("Error \(code)")
        }
    }

    private func color(for status: PingStatus) -> Color {
        switch status {
        case .healthy: .success
        case .slow: .warning
        case .down(.challenged): .warning
        case .down: .danger
        }
    }
}

extension SourceRow where Badges == EmptyView {
    init(
        record: SourceRecord,
        source: Source?,
        state: SourceState,
        update: String? = nil,
        pingToken: Int = 0,
        @ViewBuilder menu: @escaping () -> Trailing,
        onTap: @escaping () -> Void
    ) {
        self.init(
            record: record, source: source, state: state, update: update,
            pingToken: pingToken, accessory: .menu, menu: menu, badges: { EmptyView() },
            onTap: onTap)
    }
}

extension SourceRow where Trailing == EmptyView {
    init(
        record: SourceRecord,
        source: Source?,
        state: SourceState,
        update: String? = nil,
        @ViewBuilder badges: @escaping () -> Badges,
        onTap: @escaping () -> Void
    ) {
        self.init(
            record: record, source: source, state: state, update: update,
            accessory: .chevron, menu: { EmptyView() }, badges: badges, onTap: onTap)
    }
}
