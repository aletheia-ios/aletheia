//
//  ActivityNowSection.swift
//  Aletheia
//
//  Created by Angelo Carasig on 9/8/2026.
//

import SwiftUI

struct ActivityNowSection: View {
    let model: Model
    var onCancelRefresh: () -> Void = {}
    var onOpenUpdates: () -> Void = {}
    var onOpenDownloads: () -> Void = {}
    var onOpenDownloadSettings: () -> Void = {}
    var onOpenFailures: () -> Void = {}
    var onOpenTracking: () -> Void = {}
    var onOpenBookmarks: () -> Void = {}

    @Environment(\.dimensions) private var dimensions

    struct Model: Equatable {
        var refresh: RefreshState = .idle(lastChecked: nil)
        var downloads: DownloadState = .idle(stored: 0, bytes: 0)
        var failing: Int = 0
        var signedOut: [Tracker] = []
        var bookmarkedPanels: Int = 0
        var waitingForWiFi = false

        var hasBanners: Bool { waitingForWiFi || failing > 0 || !signedOut.isEmpty }

        enum RefreshState: Equatable {
            case idle(lastChecked: Date?)
            case running(scope: String?, seriesTitle: String?, completed: Int, total: Int)
        }

        enum DownloadState: Equatable {
            case idle(stored: Int, bytes: Int64)
            case active(chapters: Int, progress: Double, waiting: Bool)
        }
    }

    private enum Layout {
        static let fillOpacity = 0.05
        static let separatorOpacity = 0.1
        static let separatorHeight: CGFloat = 1
    }

    var body: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
            RefreshRow

            DownloadsRow

            BookmarksRow

            if model.hasBanners {
                Separator
            }

            if model.waitingForWiFi {
                WaitingRow
            }

            if model.failing > 0 {
                FailingRow
            }

            ForEach(model.signedOut) { tracker in
                SignedOutRow(tracker)
            }
        }
    }
}

// MARK: - Rows

extension ActivityNowSection {
    @ViewBuilder
    fileprivate var RefreshRow: some View {
        switch model.refresh {
        case .idle(let lastChecked):
            Card {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                    Text("New Chapters")
                        .font(.subheadline)
                        .fontWeight(.medium)

                    if let lastChecked {
                        LiveRelative(date: lastChecked) { relative in
                            Text("Checked \(relative)")
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    } else {
                        Text("Not checked yet")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            .contentShape(.rect)
            .tappable { onOpenUpdates() }
            .accessibilityLabel("New Chapters")

        case .running(let scope, let seriesTitle, let completed, let total):
            VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
                HStack(spacing: dimensions.spacing.space12) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.caption)
                        .foregroundStyle(.brand)
                        .symbolEffect(.rotate, options: .repeat(.continuous))

                    VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                        Text("New Chapters")
                            .font(.subheadline)
                            .fontWeight(.medium)

                        Text(
                            [scope, seriesTitle ?? "Starting"].compactMap(\.self).joined(
                                separator: " · ")
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Text("\(completed) of \(total)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()

                    Button {
                        onCancelRefresh()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.subheadline)
                            .symbolRenderingMode(.hierarchical)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("Stop checking for new chapters")

                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }

                ProgressView(value: Double(completed), total: Double(max(1, total)))
                    .tint(.brand)
            }
            .padding(dimensions.spacing.space12)
            .background(
                .primary.opacity(Layout.fillOpacity),
                in: .rect(cornerRadius: dimensions.radius.radius12)
            )
            .contentShape(.rect)
            .tappable { onOpenUpdates() }
            .accessibilityLabel(
                "New Chapters, checking \(completed) of \(total). Opens new chapters."
            )
            .accessibilityAction(named: "Stop Checking") { onCancelRefresh() }
        }
    }

    @ViewBuilder
    fileprivate var DownloadsRow: some View {
        switch model.downloads {
        case .idle(let stored, let bytes):
            Card {
                Image(systemName: "arrow.down.circle")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                    Text("Downloads")
                        .font(.subheadline)
                        .fontWeight(.medium)

                    if stored > 0 {
                        (bytes > 0
                            ? Text(
                                "^[\(stored) chapter](inflect: true) · \(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file))"
                            )
                            : Text("^[\(stored) chapter](inflect: true) in storage"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("No downloads yet")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            .contentShape(.rect)
            .tappable { onOpenDownloads() }
            .accessibilityLabel("Downloads")

        case .active(let chapters, let progress, let waiting):
            HStack(spacing: dimensions.spacing.space12) {
                VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                    Text(
                        waiting
                            ? "Waiting for Wi-Fi · ^[\(chapters) chapter](inflect: true)"
                            : "Downloading · ^[\(chapters) chapter](inflect: true)"
                    )
                    .font(.subheadline)
                    .fontWeight(.medium)

                    ProgressView(value: progress)
                        .tint(.brand)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            .padding(dimensions.spacing.space12)
            .background(
                .primary.opacity(Layout.fillOpacity),
                in: .rect(cornerRadius: dimensions.radius.radius12)
            )
            .contentShape(.rect)
            .tappable { onOpenDownloads() }
            .accessibilityLabel(
                "^[\(chapters) chapter](inflect: true) downloading. Opens the queue.")
        }
    }

    fileprivate var BookmarksRow: some View {
        Card {
            Image(systemName: "bookmark")
                .font(.caption)
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                Text("Saved Panels")
                    .font(.subheadline)
                    .fontWeight(.medium)

                Text(
                    model.bookmarkedPanels > 0
                        ? "^[\(model.bookmarkedPanels) panel](inflect: true) saved"
                        : "No panels saved yet"
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .contentShape(.rect)
        .tappable { onOpenBookmarks() }
        .accessibilityLabel(
            model.bookmarkedPanels > 0
                ? "Saved Panels, \(model.bookmarkedPanels) saved"
                : "Saved Panels, none saved"
        )
        .accessibilityHint("Opens all saved panels")
    }

    fileprivate var Separator: some View {
        Rectangle()
            .fill(.primary.opacity(Layout.separatorOpacity))
            .frame(height: Layout.separatorHeight)
            .padding(.horizontal, dimensions.spacing.space48)
            .padding(.vertical, dimensions.spacing.space4)
            .accessibilityHidden(true)
    }

    fileprivate var WaitingRow: some View {
        Banner(
            "Waiting for Wi-Fi",
            message: "Downloads start on their own once you're on Wi-Fi",
            systemImage: "wifi",
            tone: .brand,
            action: onOpenDownloadSettings
        )
    }

    fileprivate var FailingRow: some View {
        Banner(
            "^[\(model.failing) source](inflect: true) couldn't update",
            message: "Their series aren't getting new chapters",
            systemImage: "exclamationmark.triangle.fill",
            action: onOpenFailures
        )
    }

    fileprivate func SignedOutRow(_ tracker: Tracker) -> some View {
        Banner(
            "Reconnect \(tracker.name)",
            message: "Your progress isn't syncing until you sign in again",
            systemImage: "person.crop.circle.badge.exclamationmark",
            action: onOpenTracking
        )
    }

    fileprivate func Card(@ViewBuilder content: () -> some View) -> some View {
        HStack(spacing: dimensions.spacing.space12, content: content)
            .padding(dimensions.spacing.space12)
            .background(
                .primary.opacity(Layout.fillOpacity),
                in: .rect(cornerRadius: dimensions.radius.radius12))
    }
}
