//
//  DownloadQueueScreen.swift
//  Aletheia
//
//  Created by Angelo Carasig on 10/8/2026.
//

import SwiftUI
import Tagged

struct DownloadQueueScreen: View {
    let downloads: Compositor.Downloads

    @Environment(\.compositor) private var compositor
    @Environment(\.dimensions) private var dimensions
    @Environment(\.router) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var expanded = false
    @State private var storage: DownloadStorageViewModel?
    @State private var showingSettings = false
    @State private var pushes = 0

    private enum Layout {
        static let fillOpacity = 0.05
        static let tick: TimeInterval = 0.2
        static let glide: TimeInterval = 0.45
        static let collapsedLimit = 5
        static let barHeight: CGFloat = 8
    }

    private var glide: Animation? {
        reduceMotion ? nil : .easeInOut(duration: Layout.glide)
    }

    var body: some View {
        let queued = !downloads.order.isEmpty
        let stored = storage?.snapshot
        let failed = storage?.failure != nil

        ScrollView {
            VStack(alignment: .leading, spacing: dimensions.spacing.space24) {
                if !queued, !failed, stored?.isEmpty == true {
                    Empty
                } else {
                    if queued {
                        QueueSection
                    } else if stored != nil {
                        UnavailableView("No Active Downloads", systemImage: "arrow.down.circle") {
                            Text(
                                "Chapters you download will appear here while they're being saved.")
                        }
                    }

                    if failed || stored?.isEmpty != true {
                        DownloadStorageSection(vm: storage)
                    }
                }
            }
            .padding(.horizontal, dimensions.spacing.space16)
            .padding(.vertical, dimensions.spacing.space16)
        }
        .scrollIndicators(.hidden)
        .navigationTitle("Downloads")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !downloads.order.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Cancel All", role: .destructive) {
                        downloads.cancelAll()
                    }
                }
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: pushes)
        .navigationDestination(isPresented: $showingSettings) { StorageScreen(atDownloads: true) }
        .animation(.settle, value: downloads.waiting)
        .animation(.settle, value: downloads.order.count)
        .animation(.settle, value: stored?.isEmpty)
        .animation(.settle, value: expanded)
        .task {
            guard storage == nil else { return }
            let model = DownloadStorageViewModel(
                database: compositor.database, assets: compositor.assets)
            storage = model
            model.observe()
        }
    }

    private var Empty: some View {
        UnavailableView("No Downloads Yet", systemImage: "arrow.down.circle") {
            Text("Chapters you download appear here.")
        } actions: {
            Button("Open Library") { router.tab = .library }
                .buttonStyle(.glassProminent)
        }
    }
}

// MARK: - Queue

extension DownloadQueueScreen {
    fileprivate var QueueSection: some View {
        VStack(spacing: dimensions.spacing.space8) {
            if downloads.waiting {
                Banner(
                    "Waiting for Wi-Fi",
                    message: "Downloads start on their own once you're on Wi-Fi",
                    systemImage: "wifi",
                    tone: .brand,
                    action: {
                        pushes += 1
                        showingSettings = true
                    }
                )
                .transition(.opacity)
            }

            Summary

            ForEach(visibleDownloads) { download in
                Row(download)
            }

            if downloads.order.count > Layout.collapsedLimit {
                ExpandToggle
            }
        }
    }

    private var visibleDownloads: [Download] {
        expanded ? downloads.order : Array(downloads.order.prefix(Layout.collapsedLimit))
    }

    fileprivate var ExpandToggle: some View {
        let remaining = downloads.order.count - Layout.collapsedLimit

        return HStack(spacing: dimensions.spacing.space8) {
            Image(systemName: expanded ? "chevron.up" : "chevron.down")
                .contentTransition(.symbolEffect(.replace))

            Text(expanded ? "Show Less" : "Show ^[\(remaining) More Chapter](inflect: true)")
        }
        .font(.subheadline)
        .foregroundStyle(.brand)
        .frame(maxWidth: .infinity)
        .padding(dimensions.spacing.space12)
        .background(
            Palette.brand.opacity(Layout.fillOpacity),
            in: .rect(cornerRadius: dimensions.radius.radius8)
        )
        .tappable {
            withAnimation { expanded.toggle() }
        }
    }
}

// MARK: - Rows

extension DownloadQueueScreen {
    fileprivate var Summary: some View {
        let completed = downloads.completed
        let total = downloads.total
        let fraction = total > 0 ? Double(completed) / Double(total) : 0

        return VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
            HStack(alignment: .firstTextBaseline, spacing: dimensions.spacing.space4) {
                Text("\(completed)")
                    .font(.title2)
                    .fontWeight(.bold)
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(completed)))

                Text("of ^[\(total) chapter](inflect: true)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .animation(.snappy(duration: Layout.tick), value: completed)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(.primary.opacity(Layout.fillOpacity))

                    Capsule()
                        .fill(.brand)
                        .frame(width: geo.size.width * fraction)
                }
            }
            .frame(height: Layout.barHeight)
            .animation(glide, value: fraction)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(dimensions.spacing.space12)
        .background(
            .primary.opacity(Layout.fillOpacity),
            in: .rect(cornerRadius: dimensions.radius.radius12))
    }

    fileprivate func Row(_ download: Download) -> some View {
        HStack(spacing: dimensions.spacing.space12) {
            VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                Text(download.series)
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .lineLimit(1)

                Text(download.title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                Status(download)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: dimensions.spacing.space12) {
                if download.isFailed {
                    Button {
                        downloads.enqueue(chapter: download.id)
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.caption)
                            .foregroundStyle(.brand)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Retry download")
                }

                Button {
                    downloads.cancel(chapter: download.id)
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Remove from queue")
            }
        }
        .padding(dimensions.spacing.space12)
        .background(
            .primary.opacity(Layout.fillOpacity),
            in: .rect(cornerRadius: dimensions.radius.radius12))
    }

    @ViewBuilder
    fileprivate func Status(_ download: Download) -> some View {
        switch download.state {
        case .queued:
            Text("Waiting")
                .font(.caption2)
                .foregroundStyle(.tertiary)

        case .preparing:
            Text("Preparing")
                .font(.caption2)
                .foregroundStyle(.tertiary)

        case .downloading:
            VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                ProgressView(value: download.fraction)
                    .tint(.brand)
                    .animation(glide, value: download.fraction)

                Text("\(download.pagesDone) of ^[\(download.pagesTotal) page](inflect: true)")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(download.pagesDone)))
                    .animation(.snappy(duration: Layout.tick), value: download.pagesDone)
            }
            .padding(.top, dimensions.spacing.space2)

        case .failed(let reason):
            Text(reason)
                .font(.caption2)
                .foregroundStyle(.danger)
                .lineLimit(2)
        }
    }
}
