//
//  UpdatesScreen.swift
//  Aletheia
//
//  Created by Angelo Carasig on 10/8/2026.
//

import Charts
import SwiftUI
import Tagged

struct UpdatesScreen: View {
    @Environment(\.compositor) private var compositor
    @Environment(\.dimensions) private var dimensions
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var vm: UpdatesViewModel?
    @Namespace private var zoom
    @State private var selectedDay: Date?
    @State private var detailsOpens = 0
    @State private var reading: ReadingTarget?
    @State private var confirmingRefresh = false
    @State private var stopped = false
    @State private var counted: Double = 0
    @State private var grown: Double = 0

    init(vm: UpdatesViewModel? = nil) {
        _vm = State(initialValue: vm)
    }

    private struct ReadingTarget: Identifiable, Hashable {
        let seriesId: SeriesRecord.ID
        let chapterId: ChapterRecord.ID
        var id: ChapterRecord.ID { chapterId }
    }

    private var phase: LoadPhase {
        if let vm {
            if vm.failure != nil {
                .failed
            } else if vm.entries == nil {
                .pending
            } else if vm.isEmpty {
                .empty
            } else {
                .content
            }
        } else {
            .pending
        }
    }

    var body: some View {
        ZStack {
            switch phase {
            case .content:
                if let entries = vm?.entries {
                    Content(entries, activity: vm?.activity ?? [])
                        .transition(.opacity)
                }
            case .empty:
                if compositor.refresh.isRunning {
                    ScrollView {
                        Queue
                            .padding(.horizontal, dimensions.screenMargin)
                            .padding(.vertical, dimensions.spacing.space16)
                    }
                    .scrollIndicators(.hidden)
                    .transition(.opacity)
                } else {
                    UnavailableView("No New Chapters", systemImage: "bell.slash") {
                        Text("Series in your library will appear here when they get new chapters.")
                    }
                    .transition(.opacity)
                }
            case .failed:
                if let vm, let failure = vm.failure {
                    UnavailableView(failure.title, systemImage: "exclamationmark.triangle") {
                        Text(failure.message)
                    } actions: {
                        if failure.isRetryable {
                            Button("Try Again") { vm.retry() }
                                .buttonStyle(.glassProminent)
                        }
                    }
                    .transition(.opacity)
                }
            default:
                Skeleton
                    .transition(.opacity)
            }
        }
        .animation(.settle, value: phase)
        .animation(.settle, value: compositor.refresh.isRunning)
        .navigationTitle("New Chapters")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    confirmingRefresh = true
                } label: {
                    Label("Refresh Library", systemImage: "arrow.clockwise")
                        .symbolEffect(
                            .rotate, options: .repeat(.continuous),
                            isActive: compositor.refresh.isRunning && !reduceMotion)
                }
                .disabled(compositor.refresh.total > 0)
            }
        }
        .sensoryFeedback(trigger: compositor.refresh.isRunning) { _, running in
            running ? .impact(weight: .light) : stopped ? nil : .success
        }
        .sensoryFeedback(.selection, trigger: selectedDay)
        .sensoryFeedback(.impact(weight: .medium), trigger: detailsOpens)
        .onChange(of: compositor.refresh.isRunning) { _, running in
            if running { stopped = false }
        }
        .alert("Refresh Library?", isPresented: $confirmingRefresh) {
            Button("Refresh") { compositor.refresh.start() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Every series in your library will be checked for new chapters.")
        }
        .navigationDestination(item: $reading) { target in
            ReaderScreen(seriesId: target.seriesId, chapterId: target.chapterId)
        }
        .task {
            guard vm == nil else { return }
            let model = UpdatesViewModel(
                database: compositor.database,
                assets: compositor.assets,
                registry: compositor.registry
            )
            vm = model
            model.observe()
            if compositor.refresh.isRunning { await model.loadQueue() }
        }
        .task(id: compositor.refresh.isRunning) {
            guard compositor.refresh.isRunning else { return }
            await vm?.loadQueue()
        }
    }

    @ViewBuilder
    fileprivate var Queue: some View {
        if compositor.refresh.isRunning {
            let concealed = vm?.queueConcealed ?? VisibilityGate.Concealed()
            RefreshQueueSection(
                refresh: compositor.refresh,
                covers: vm?.queueCovers ?? [:],
                sourceIDs: vm?.queueSourceIDs ?? [:],
                obscures: { [privacy = compositor.privacy] in
                    concealed.obscures($0, privacy: privacy)
                },
                onStop: {
                    stopped = true
                    compositor.refresh.cancel()
                }
            )
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }
}

// MARK: - Content

extension UpdatesScreen {
    fileprivate var Skeleton: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: dimensions.spacing.space24) {
                VStack(alignment: .leading, spacing: dimensions.spacing.space16) {
                    VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
                        Bar(Layout.skeletonCaptionWidth, Layout.skeletonCaption)

                        HStack(spacing: dimensions.spacing.space12) {
                            SkeletonTile
                            SkeletonTile
                            SkeletonTile
                        }
                    }

                    VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                        Bar(Layout.skeletonTitleWidth, Layout.skeletonTitle)
                        Bar(Layout.skeletonSubtitleWidth, Layout.skeletonCaption)
                    }

                    RoundedRectangle(
                        cornerRadius: dimensions.radius.radius12, style: .continuous
                    )
                    .fill(.primary.opacity(Layout.fillOpacity))
                    .frame(height: Layout.chartHeight)
                }

                Bar(Layout.skeletonHeaderWidth, Layout.skeletonTitle)

                VStack(spacing: dimensions.spacing.space12) {
                    ForEach(0..<Layout.skeletonCards, id: \.self) { _ in
                        SkeletonCard
                    }
                }
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.vertical, dimensions.spacing.space16)
        }
        .scrollDisabled(true)
        .scrollIndicators(.hidden)
        .shimmer()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    fileprivate func Bar(_ width: CGFloat, _ height: CGFloat) -> some View {
        Capsule()
            .fill(.primary.opacity(Layout.fillOpacity))
            .frame(width: width, height: height)
    }

    fileprivate var SkeletonTile: some View {
        VStack(spacing: dimensions.spacing.space4) {
            Bar(Layout.skeletonTileValueWidth, Layout.skeletonTitle)
            Bar(Layout.skeletonTileLabelWidth, Layout.skeletonCaption)

            Color.clear
                .frame(height: Layout.trendRowHeight)
                .padding(.top, dimensions.spacing.space8)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, dimensions.spacing.space12)
        .padding(.horizontal, dimensions.spacing.space8)
        .background(
            .primary.opacity(Layout.fillOpacity),
            in: .rect(cornerRadius: dimensions.radius.radius12))
    }

    fileprivate var SkeletonCard: some View {
        HStack(spacing: dimensions.spacing.space12) {
            RoundedRectangle(cornerRadius: dimensions.radius.radius8, style: .continuous)
                .fill(.primary.opacity(Layout.fillOpacity))
                .aspectRatio(Layout.skeletonCoverAspect, contentMode: .fit)
                .frame(width: Layout.skeletonCoverWidth)

            VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                Bar(Layout.skeletonRowTitleWidth, Layout.skeletonTitle)
                Bar(Layout.skeletonRowMetaWidth, Layout.skeletonCaption)
                Bar(Layout.skeletonRowDateWidth, Layout.skeletonCaption)
            }

            Spacer(minLength: 0)
        }
        .padding(dimensions.spacing.space12)
        .background(
            Palette.surface,
            in: .rect(cornerRadius: dimensions.radius.radius12, style: .continuous))
    }

    fileprivate func Content(_ entries: [HomeViewModel.UpdateEntry], activity: [Date]) -> some View
    {
        let buckets = UpdateBuckets.week(activity)
        let filtered =
            selectedDay.map { day in
                entries.filter { Calendar.current.isDate($0.latest, inSameDayAs: day) }
            } ?? entries

        return ScrollView {
            VStack(alignment: .leading, spacing: dimensions.spacing.space24) {
                Queue

                StatsSection(entries, buckets: buckets)

                SectionHeader(selectedDay.map(dayLabel) ?? "All Updates")

                if selectedDay != nil, filtered.isEmpty {
                    Text("No series updated on this day.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, dimensions.spacing.space24)
                } else {
                    GlassEffectContainer(spacing: dimensions.spacing.space12) {
                        LazyVStack(spacing: dimensions.spacing.space12) {
                            ForEach(filtered) { entry in
                                NavigationLink {
                                    DetailsScreen(entry: .library(entry.id))
                                        .navigationTransition(
                                            .zoom(sourceID: "updates-\(entry.id)", in: zoom))
                                } label: {
                                    UpdateCard(
                                        title: entry.title,
                                        cover: entry.cover,
                                        count: entry.count,
                                        latest: entry.latest,
                                        authors: entry.authors,
                                        sources: entry.sources,
                                        totalChapters: entry.totalChapters,
                                        readChapters: entry.readChapters,
                                        next: entry.target.number,
                                        zoom: ZoomSource(
                                            id: "updates-\(entry.id)", namespace: zoom),
                                        sourceID: entry.sourceId
                                    )
                                    .contentShape(.rect)
                                }
                                .buttonStyle(.plain)
                                .simultaneousGesture(TapGesture().onEnded { detailsOpens += 1 })
                                .contextMenu {
                                    UpdateCard.Actions(
                                        target: entry.target,
                                        onRead: {
                                            reading = ReadingTarget(
                                                seriesId: entry.id,
                                                chapterId: entry.target.chapterId)
                                        },
                                        onMarkRead: { Task { await vm?.markNewRead([entry.id]) } })
                                }
                                .transition(cardTransition)
                            }
                        }
                        .animation(reduceMotion ? .default : .settle, value: filtered.map(\.id))
                    }
                }
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.vertical, dimensions.spacing.space16)
        }
        .scrollIndicators(.hidden)
        .refreshable { confirmingRefresh = !compositor.refresh.isRunning }
        .task {
            guard counted == 0 else { return }
            guard !reduceMotion else {
                counted = 1
                grown = 1
                return
            }
            CountUpHaptic.play(duration: Layout.rollDuration)
            withAnimation(.easeOut(duration: Layout.rollDuration)) { counted = 1 }
            withAnimation(.bouncy(duration: Layout.growDuration)) { grown = 1 }
        }
        .animation(.settle, value: selectedDay)
    }

    private var cardTransition: AnyTransition {
        reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity)
    }

    fileprivate func StatsSection(
        _ entries: [HomeViewModel.UpdateEntry], buckets: [UpdateBuckets.Bucket]
    )
        -> some View
    {
        let calendar = Calendar.current
        let series = entries.filter { entry in
            selectedDay.map { calendar.isDate(entry.latest, inSameDayAs: $0) }
                ?? calendar.isDateInToday(entry.latest)
        }
        let chapters =
            selectedDay
            .map { day in buckets.first { calendar.isDate($0.start, inSameDayAs: day) }?.count ?? 0
            }
            ?? (buckets.last?.count ?? 0)
        let unread = series.reduce(0) { $0 + $1.count }

        let previousSeries = entries.filter { calendar.isDateInYesterday($0.latest) }
        let previousChapters = buckets.count >= 2 ? buckets[buckets.count - 2].count : 0
        let previousUnread = previousSeries.reduce(0) { $0 + $1.count }
        let comparable = selectedDay == nil

        return VStack(alignment: .leading, spacing: dimensions.spacing.space16) {
            VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
                Text(selectedDay.map(dayLabel) ?? "Today")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .contentTransition(.opacity)

                HStack(spacing: dimensions.spacing.space12) {
                    StatTile(
                        label: "Series Updated", value: series.count,
                        trend: comparable
                            ? (current: series.count, previous: previousSeries.count) : nil,
                        reservesTrend: comparable)
                    StatTile(
                        label: "New Chapters", value: chapters,
                        trend: comparable
                            ? (current: chapters, previous: previousChapters) : nil,
                        reservesTrend: comparable)
                    StatTile(
                        label: "Unread", value: unread,
                        trend: comparable ? (current: unread, previous: previousUnread) : nil,
                        reservesTrend: comparable)
                }
            }

            VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                Text("Update Activity")
                    .font(.title3)
                    .fontWeight(.bold)

                Group {
                    if buckets.allSatisfy({ $0.count == 0 }) {
                        Text("No new chapters in the last 7 days")
                    } else {
                        Text("New chapters by publish date, last 7 days")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            ActivityChart(buckets)
        }
    }

    fileprivate func StatTile(
        label: String, value: Int, trend: (current: Int, previous: Int)? = nil,
        reservesTrend: Bool = true
    ) -> some View {
        VStack(spacing: dimensions.spacing.space4) {
            CountingText(value: counted * Double(value)) { "\(Int($0.rounded()))" }
                .font(.title3)
                .fontWeight(.bold)

            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)

            if reservesTrend {
                Group {
                    if let trend {
                        TrendBadge(trend)
                    } else {
                        Color.clear
                    }
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
                .frame(height: Layout.trendRowHeight)
                .padding(.top, dimensions.spacing.space8)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, dimensions.spacing.space12)
        .padding(.horizontal, dimensions.spacing.space8)
        .background(
            .primary.opacity(Layout.fillOpacity),
            in: .rect(cornerRadius: dimensions.radius.radius12))
    }

    fileprivate func TrendBadge(_ trend: (current: Int, previous: Int)) -> some View {
        let delta = trend.current - trend.previous
        let icon = delta > 0 ? "arrow.up.right" : delta < 0 ? "arrow.down.right" : "arrow.right"
        let tint: Color =
            delta > 0 ? Palette.successText : delta < 0 ? Palette.dangerVivid : .secondary

        return HStack(spacing: dimensions.spacing.space2) {
            Image(systemName: icon)
                .contentTransition(.symbolEffect(.replace))
            Text("\(trend.previous) yesterday")
                .contentTransition(.numericText(value: Double(trend.previous)))
        }
        .font(.system(size: Layout.trendFontSize))
        .fontDesign(.monospaced)
        .foregroundStyle(tint)
    }

    fileprivate func ActivityChart(_ buckets: [UpdateBuckets.Bucket]) -> some View {
        Chart(buckets) { bucket in
            BarMark(
                x: .value("Day", bucket.start, unit: .day),
                y: .value("Chapters", Double(bucket.count) * grown),
                width: .fixed(Layout.barWidth)
            )
            .clipShape(.rect(cornerRadius: Layout.barRadius))
            .foregroundStyle(Palette.brand)
            .opacity(
                selectedDay == nil || selectedDay == bucket.start ? 1 : Layout.unselectedOpacity
            )
            .annotation(position: .top, spacing: dimensions.spacing.space4) {
                if bucket.count > 0 {
                    Text("\(bucket.count)")
                        .font(.caption2)
                        .fontWeight(.semibold)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .opacity(
                            selectedDay == nil || selectedDay == bucket.start
                                ? 1 : Layout.unselectedOpacity)
                }
            }
        }
        .chartXScale(domain: xDomain(buckets))
        .chartXSelection(value: selection(over: buckets))
        .chartGesture { proxy in
            SpatialTapGesture()
                .onEnded { proxy.selectXValue(at: $0.location.x) }
        }
        .chartYAxis {
            AxisMarks(position: .leading) {
                AxisGridLine().foregroundStyle(.quaternary)
                AxisValueLabel()
                    .font(.caption2)
                    .foregroundStyle(.muted)
            }
        }
        .chartXAxis {
            AxisMarks(values: buckets.map(\.start) + [xDomain(buckets).upperBound]) { value in
                AxisValueLabel(centered: true) {
                    if let date = value.as(Date.self), date < xDomain(buckets).upperBound {
                        Text(String(date.formatted(.dateTime.weekday(.abbreviated)).prefix(2)))
                            .font(.caption2)
                            .foregroundStyle(.muted)
                    }
                }
            }
        }
        .chartYScale(domain: 0...Double(max(buckets.map(\.count).max() ?? 0, 1)) * Layout.headroom)
        .frame(height: Layout.chartHeight)
        .animation(.snappy, value: selectedDay)
    }

    private func xDomain(_ buckets: [UpdateBuckets.Bucket]) -> ClosedRange<Date> {
        guard let first = buckets.first?.start, let last = buckets.last?.start,
            let end = Calendar.current.date(byAdding: .day, value: 1, to: last)
        else { return Date.now...Date.now }

        return first...end
    }

    private func selection(over buckets: [UpdateBuckets.Bucket]) -> Binding<Date?> {
        Binding(
            get: { nil },
            set: { value in
                guard let value,
                    let match = buckets.first(where: {
                        Calendar.current.isDate($0.start, inSameDayAs: value)
                    })
                else { return }
                selectedDay = selectedDay == match.start ? nil : match.start
            }
        )
    }

    private func dayLabel(_ date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return "Today" }
        if calendar.isDateInYesterday(date) { return "Yesterday" }
        return date.formatted(.dateTime.weekday(.wide).day().month(.abbreviated))
    }

    private enum Layout {
        static let fillOpacity = 0.05
        static let skeletonCards = 5
        static let skeletonCaption: CGFloat = 12
        static let skeletonCaptionWidth: CGFloat = 64
        static let skeletonTitle: CGFloat = 20
        static let skeletonTitleWidth: CGFloat = 132
        static let skeletonSubtitleWidth: CGFloat = 216
        static let skeletonHeaderWidth: CGFloat = 108
        static let skeletonTileValueWidth: CGFloat = 32
        static let skeletonTileLabelWidth: CGFloat = 56
        static let skeletonCoverWidth: CGFloat = 64
        static let skeletonCoverAspect: CGFloat = 11 / 16
        static let skeletonRowTitleWidth: CGFloat = 152
        static let skeletonRowMetaWidth: CGFloat = 96
        static let skeletonRowDateWidth: CGFloat = 72
        static let chartHeight: CGFloat = 168
        static let rollDuration: TimeInterval = 1.1
        static let growDuration: TimeInterval = 0.55
        static let headroom = 1.2
        static let barWidth: CGFloat = 34
        static let barRadius: CGFloat = 4
        static let unselectedOpacity = 0.35
        static let trendFontSize: CGFloat = 9
        static let trendRowHeight: CGFloat = 14
    }
}
