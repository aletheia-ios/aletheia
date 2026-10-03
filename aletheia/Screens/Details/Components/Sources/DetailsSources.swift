//
//  DetailsSources.swift
//  aletheia
//
//  Created by Angelo Carasig on 6/8/2026.
//

import SwiftUI

struct DetailsSources: View {
    let origins: [Origin]
    var retrying: Set<Int64> = []
    var onSetPrimary: (Int64) -> Void
    var onReorder: ([Int64]) -> Void
    var onSplit: (Int64) -> Void
    var onRemove: (Int64) -> Void
    var onRetry: (Int64) -> Void = { _ in }

    @State private var ordering = false
    @State private var inspecting: Origin?

    @Environment(\.dimensions) private var dimensions
    @Environment(\.openURL) private var openURL

    private enum Layout {
        static let iconSize: CGFloat = 44
        static let rankWidth: CGFloat = 20
        static let placeholderOpacity: Double = 0.06
        static let unavailableOpacity: Double = 0.5
        static let slugLength = 8
        static let retryFill: Double = 0.1
        static let settle: Animation = .smooth(duration: 0.3)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space16) {
            SectionHeader("Sources")

            VStack(spacing: dimensions.spacing.space16) {
                ForEach(origins) { origin in
                    Row(origin)
                }
            }
        }
        .animation(Layout.settle, value: origins)
        .sheet(isPresented: $ordering) {
            OriginOrder(origins: origins, onCommit: onReorder)
        }
        .sheet(item: $inspecting) { origin in
            OriginDetail(origin: origin)
        }
    }

    private func Row(_ origin: Origin) -> some View {
        HStack(spacing: dimensions.spacing.space12) {
            Rank(origin)

            Icon(origin)
                .contentShape(.rect)
                .tappable { inspecting = origin }

            Details(origin)

            Spacer(minLength: 0)

            Actions(origin)
        }
        .opacity(origin.unavailable ? Layout.unavailableOpacity : 1)
    }

    private func Rank(_ origin: Origin) -> some View {
        Text("\(origin.priority + 1)")
            .font(.caption)
            .fontWeight(.bold)
            .foregroundStyle(origin.priority == 0 ? .brandText : .muted)
            .frame(width: Layout.rankWidth)
            .contentTransition(.numericText())
    }

    @ViewBuilder
    private func Icon(_ origin: Origin) -> some View {
        if let icon = origin.icon, !origin.unavailable {
            SourceIcon(
                icon, size: Layout.iconSize, cornerRadius: dimensions.radius.radius12)
        } else {
            Image(systemName: "questionmark")
                .font(.footnote)
                .foregroundStyle(.muted)
                .frame(width: Layout.iconSize, height: Layout.iconSize)
                .background(
                    .primary.opacity(Layout.placeholderOpacity),
                    in: .rect(cornerRadius: dimensions.radius.radius12)
                )
        }
    }

    private func Details(_ origin: Origin) -> some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
            VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                HStack(alignment: .firstTextBaseline, spacing: dimensions.spacing.space8) {
                    Text(origin.name)
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .lineLimit(1)

                    State(origin)
                }

                Subtitle(origin)
            }
            .contentShape(.rect)
            .tappable { inspecting = origin }

            if origin.failing {
                Trouble(origin)
            }
        }
    }

    @ViewBuilder
    private func Trouble(_ origin: Origin) -> some View {
        if let reason = origin.failureReason {
            VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                Group {
                    if let failedDate = origin.failedDate {
                        LiveRelative(date: failedDate) { relative in
                            Text("\(reason) Last tried \(relative).")
                        }
                    } else {
                        Text(reason)
                    }
                }
                .font(.caption2)
                .foregroundStyle(.warningText)
                .lineLimit(2)

                Retry(origin)
            }
        }
    }

    @ViewBuilder
    private func Retry(_ origin: Origin) -> some View {
        if retrying.contains(origin.id) {
            ProgressView()
                .controlSize(.small)
        } else {
            Text("Try Again")
                .font(.caption2)
                .fontWeight(.medium)
                .foregroundStyle(.brand)
                .padding(.horizontal, dimensions.spacing.space12)
                .padding(.vertical, dimensions.spacing.space4)
                .background(.brand.opacity(Layout.retryFill), in: .capsule)
                .tappable { onRetry(origin.id) }
        }
    }

    @ViewBuilder
    private func State(_ origin: Origin) -> some View {
        switch origin.availability {
        case .available where origin.priority == 0:
            Badge(text: "PRIMARY", tone: .brand, size: .compact)
        case .available: EmptyView()
        case .disabled: Badge(text: "DISABLED", tone: .warning, size: .compact)
        case .unconfigured: Badge(text: "NEEDS SETUP", tone: .warning, size: .compact)
        case .failing: Badge(text: "FAILING", tone: .warning, size: .compact)
        case .disconnected: Badge(text: "DISCONNECTED", tone: .neutral, size: .compact)
        }
    }

    private var duplicatedNames: Set<String> {
        Set(Dictionary(grouping: origins, by: \.name).filter { $1.count > 1 }.keys)
    }

    @ViewBuilder
    private func Subtitle(_ origin: Origin) -> some View {
        HStack(spacing: dimensions.spacing.space4) {
            if origin.quotable {
                Text(origin.slug)
                    .monospaced()
                Text("·")
            } else if duplicatedNames.contains(origin.name) {
                Text(marker(for: origin.slug))
                Text("·")
            }

            Text("^[\(origin.chapterCount) chapter](inflect: true)")
        }
        .font(.caption2)
        .foregroundStyle(.muted)
        .lineLimit(1)
    }

    private func marker(for slug: String) -> String {
        slug.count <= Layout.slugLength ? slug : slug.prefix(Layout.slugLength) + "..."
    }

    private func Actions(_ origin: Origin) -> some View {
        Menu {
            Button {
                onSetPrimary(origin.id)
            } label: {
                Label("Set as Primary", systemImage: "star")
            }
            .disabled(origin.priority == 0)

            Button {
                ordering = true
            } label: {
                Label("Change Priority", systemImage: "arrow.up.arrow.down")
            }
            .disabled(origins.count <= 1)

            Button {
                guard let url = origin.url else { return }
                openURL(url)
            } label: {
                Label("Open in Browser", systemImage: "safari")
            }
            .disabled(origin.url == nil)

            Button {
                guard let url = origin.url else { return }
                UIPasteboard.general.string = url.absoluteString
            } label: {
                Label("Copy Link", systemImage: "doc.on.doc")
            }
            .disabled(origin.url == nil)

            if origin.quotable {
                Button {
                    UIPasteboard.general.string = origin.slug
                } label: {
                    Label("Copy Code", systemImage: "number")
                }
            }

            Divider()

            Button {
                onSplit(origin.id)
            } label: {
                Label("Split into New Series", systemImage: "arrow.triangle.branch")
            }
            .disabled(origins.count <= 1)

            Button(role: .destructive) {
                onRemove(origin.id)
            } label: {
                Label("Remove Source", systemImage: "trash")
            }
            .disabled(origins.count <= 1)
        } label: {
            Image(systemName: "ellipsis")
                .font(.footnote)
                .foregroundStyle(.muted)
                .frame(width: dimensions.size.control, height: dimensions.size.control)
                .contentShape(.rect)
        }
    }
}

extension DetailsSources {
    typealias Origin = DetailsComposer.Sources.Origin
}
