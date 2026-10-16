//
//  DetailsMetadata.swift
//  aletheia
//
//  Created by Angelo Carasig on 6/8/2026.
//

import SwiftUI

struct DetailsMetadata: View {
    let classification: Classification?
    let publication: Publication?
    let readCount: Int
    let totalCount: Int
    let lastFetchedDate: Date?
    let lastReadDate: Date?
    let panelCount: Int
    let panelChapter: Double?
    let sessionCount: Int
    let readSeconds: Int
    let seriesId: SeriesRecord.ID?
    let onOpenPanels: () -> Void
    let onOpenHistory: () -> Void
    let onOpenInsights: () -> Void

    @Environment(\.dimensions) private var dimensions
    @Environment(\.database) private var database
    @Environment(\.compositor) private var compositor

    @State private var position = ScrollPosition(idType: Pane.self)
    @State private var insights: InsightsViewModel.Snapshot?
    @State private var fact: InsightsViewModel.Fact?

    private enum Layout {
        static let cellPadding: CGFloat = 10
        static let fillOpacity: Double = 0.05
        static let percent: Double = 100
        static let pill: CGFloat = 8
        static let activePill: CGFloat = 20
        static let pillHeight: CGFloat = 4
        static let idlePill: Double = 0.45
    }

    private struct InsightsKey: Hashable {
        let series: SeriesRecord.ID?
        let read: Int
        let sessions: Int
    }

    private enum Pane: CaseIterable {
        case progress
        case history
    }

    var body: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space16) {
            SectionHeader("Details")

            HStack {
                Badges
                Spacer(minLength: 0)
                Indicator
            }

            Stats
        }
    }

    @ViewBuilder
    private var Badges: some View {
        if classification != nil || publication != nil {
            HStack(spacing: dimensions.spacing.space8) {
                if let classification {
                    Badge(text: classification.label, tone: classification.tone)
                }

                if let publication {
                    Badge(text: publication.label, tone: publication.tone)
                }
            }
        }
    }

    private var Indicator: some View {
        let current = position.viewID(type: Pane.self) ?? .progress

        return HStack(spacing: dimensions.spacing.space4) {
            ForEach(Pane.allCases, id: \.self) { pane in
                let active = pane == current
                Capsule()
                    .fill(.primary.opacity(active ? 1 : Layout.idlePill))
                    .frame(width: active ? Layout.activePill : Layout.pill, height: Layout.pillHeight)
            }
        }
        .animation(.snappy, value: current)
        .accessibilityHidden(true)
    }

    private var Stats: some View {
        ScrollView(.horizontal) {
            HStack(spacing: dimensions.spacing.space8) {
                Page {
                    Cell(
                        label: "Progress",
                        value: progress,
                        subtitle: Text(progressSubtitle)
                    )
                    Cell(
                        label: "Refreshed",
                        subtitle: Text(fresh ? "Up to date" : "-"),
                        content: { Elapsed(lastFetchedDate) }
                    )
                    Cell(
                        label: "Last Read",
                        subtitle: Text("-"),
                        content: { Elapsed(lastReadDate) }
                    )
                }
                .id(Pane.progress)

                Page {
                    Cell(
                        label: "Saved Panels",
                        value: panelCount > 0 ? "\(panelCount)" : "-",
                        subtitle: panelChapter.map { Text("Latest Ch. \(ReadingFormat.number($0))") }
                            ?? Text("None yet"),
                        onOpen: onOpenPanels
                    )
                    Cell(
                        label: "Read History",
                        value: sessionCount > 0 ? ReadingFormat.duration(readSeconds) : "-",
                        subtitle: sessionCount > 0
                            ? Text("^[\(sessionCount) session](inflect: true)")
                            : Text("Not read yet"),
                        onOpen: onOpenHistory
                    )
                    InsightsCell
                }
                .id(Pane.history)
            }
            .scrollTargetLayout()
        }
        .scrollIndicators(.hidden)
        .scrollTargetBehavior(.viewAligned(limitBehavior: .always))
        .scrollPosition($position)
        .accessibilityIdentifier("details.stats")
    }

    private func Page(@ViewBuilder content: () -> some View) -> some View {
        HStack(spacing: dimensions.spacing.space8) {
            content()
        }
        .containerRelativeFrame(.horizontal)
    }

    @ViewBuilder
    private var InsightsCell: some View {
        Group {
            if let insights, insights.isUnlocked {
                Cell(
                    label: "Insights",
                    value: fact.map(value) ?? "-",
                    subtitle: fact.map(subtitle) ?? Text("Your reading story"),
                    onOpen: onOpenInsights
                )
            } else {
                Cell(
                    label: "Insights",
                    value: "Not yet",
                    subtitle: Text("Keep reading")
                )
                .overlay(alignment: .topTrailing) {
                    Image(systemName: "lock.fill")
                        .font(.caption2)
                        .foregroundStyle(.muted)
                        .padding(Layout.cellPadding)
                }
            }
        }
        .task(id: InsightsKey(series: seriesId, read: readCount, sessions: sessionCount)) {
            await loadInsights()
        }
    }

    private func loadInsights() async {
        guard let seriesId,
            let snapshot = await InsightsViewModel.snapshot(
                for: seriesId, database: database, assets: compositor.assets)
        else { return }

        insights = snapshot
        let facts = snapshot.facts
        if let fact, let same = facts.first(where: { $0.kind == fact.kind }) {
            self.fact = same
        } else {
            fact = facts.randomElement()
        }
    }

    private func value(_ fact: InsightsViewModel.Fact) -> String {
        switch fact {
        case .rank(let rank): "#\(rank)"
        case .busiest(let chapters): "\(chapters) chapters"
        case .habit(_, let share): "\(Int((share * Layout.percent).rounded()))%"
        case .gap(let gap): ReadingFormat.span(from: gap.start, to: gap.end)
        case .position(let position): "#\(position)"
        }
    }

    private func subtitle(_ fact: InsightsViewModel.Fact) -> Text {
        switch fact {
        case .rank: Text("most-read series")
        case .busiest: Text("read in one day")
        case .habit(.morning, _): Text("read in the morning")
        case .habit(.afternoon, _): Text("read in the afternoon")
        case .habit(.evening, _): Text("read in the evening")
        case .habit(.night, _): Text("read at night")
        case .gap: Text("longest break")
        case .position: Text("added to your library")
        }
    }

    @ViewBuilder
    private func Elapsed(_ date: Date?) -> some View {
        if let date {
            LiveRelativeText(date: date)
        } else {
            Text("Never")
        }
    }

    @ViewBuilder
    private func Cell(
        label: String,
        value: String? = nil,
        subtitle: Text,
        onOpen: (() -> Void)? = nil,
        @ViewBuilder content: () -> some View = { EmptyView() }
    ) -> some View {
        let card = CellBody(label: label, value: value, subtitle: subtitle, content: content)
            .overlay(alignment: .topTrailing) {
                if onOpen != nil {
                    Image(systemName: "arrow.up.right")
                        .font(.caption2)
                        .fontWeight(.bold)
                        .foregroundStyle(.brand)
                        .padding(Layout.cellPadding)
                }
            }

        if let onOpen {
            card.tappable(action: onOpen)
        } else {
            card
        }
    }

    private func CellBody(
        label: String,
        value: String?,
        subtitle: Text,
        @ViewBuilder content: () -> some View
    ) -> some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.muted)

            Group {
                if let value {
                    Text(value)
                } else {
                    content()
                }
            }
            .font(.subheadline)
            .fontWeight(.semibold)

            subtitle
                .font(.caption2)
                .foregroundStyle(.muted)
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Layout.cellPadding)
        .background(
            .primary.opacity(Layout.fillOpacity),
            in: .rect(cornerRadius: dimensions.radius.radius8)
        )
    }

    private var fresh: Bool {
        guard let lastFetchedDate else { return false }
        return Date.now.timeIntervalSince(lastFetchedDate) < Constants.Refresh.staleAfter
    }

    private var progress: String {
        totalCount > 0 ? "\(readCount)/\(totalCount)" : "-"
    }

    private var progressSubtitle: String {
        guard totalCount > 0 else { return "No chapters" }
        let percent = Int((Double(readCount) / Double(totalCount)) * Layout.percent)
        return "\(percent)% complete"
    }

    private func relative(_ date: Date?) -> String {
        date?.formatted(.relative(presentation: .named)) ?? "Never"
    }
}
