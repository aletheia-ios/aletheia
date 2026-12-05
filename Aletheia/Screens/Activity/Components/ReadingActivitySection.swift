//
//  ReadingActivitySection.swift
//  Aletheia
//
//  Created by Angelo Carasig on 9/8/2026.
//

import SwiftUI
import Tagged

struct ReadingActivitySection: View {
    @Environment(\.compositor) private var compositor
    @Environment(\.dimensions) private var dimensions
    @Environment(\.router) private var router

    @State private var vm: StatsViewModel?
    @AppStorage(Preferences.Key.statsScope) private var scope = Preferences.Default.statsScope
    @AppStorage(Preferences.Key.statsMetric) private var metric = Preferences.Default.statsMetric

    @State private var anchor: Date = .now
    @State private var selected: Date?
    @State private var route: SeriesEntry?
    @State private var detailsOpens = 0
    @State private var reading: ReadingTarget?

    private struct ReadingTarget: Identifiable, Hashable {
        let seriesId: SeriesRecord.ID
        let chapterId: ChapterRecord.ID
        var id: ChapterRecord.ID { chapterId }
    }

    @State private var zoomSource: String?
    @Namespace private var zoom
    @State private var counted: Double = 0
    @State private var lifted = false
    @State private var rolled = false

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(vm: StatsViewModel? = nil) {
        _vm = State(initialValue: vm)
    }

    private enum Layout {
        static let heatWeeks = 16
        static let fillOpacity = 0.05
        static let rollDuration: TimeInterval = 1.1
        static let rollLift: CGFloat = 1.05
        static let snapDuration: TimeInterval = 0.32

        static var heatStart: Date {
            Calendar.current.date(byAdding: .weekOfYear, value: -(heatWeeks - 1), to: .now) ?? .now
        }
    }

    private var highlight: DateInterval? {
        let calendar = Calendar.current
        return calendar.dateInterval(of: scope == .day ? .day : .weekOfYear, for: anchor)
    }

    private var phase: LoadPhase {
        if let vm {
            if vm.failure != nil {
                .failed
            } else if vm.snapshot == nil {
                .pending
            } else if vm.snapshot?.isEmpty == true {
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
                if let snapshot = vm?.snapshot {
                    Content(snapshot)
                        .transition(.opacity)
                }
            case .empty:
                UnavailableView("No Reading Activity Yet", systemImage: "book.closed") {
                    Text("Start reading and your activity shows up here.")
                } actions: {
                    Button("Open Library") { router.tab = .library }
                        .buttonStyle(.glassProminent)
                }
                .transition(.opacity)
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
                ReadingActivitySkeleton()
                    .shimmer()
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .transition(.opacity)
            }
        }
        .animation(.settle, value: phase)
        .endsInterval(.activityReady, when: phase != .pending)
        .navigationDestination(item: $route) { entry in
            DetailsScreen(entry: entry)
                .navigationTransition(.zoom(sourceID: zoomSource ?? "", in: zoom))
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: detailsOpens)
        .navigationDestination(item: $reading) { target in
            ReaderScreen(seriesId: target.seriesId, chapterId: target.chapterId)
        }
        .task {
            guard vm == nil else { return }
            let model = StatsViewModel(database: compositor.database)
            vm = model
            model.observe()
        }
    }
}

// MARK: - Content

extension ReadingActivitySection {
    fileprivate func Content(_ snapshot: StatsViewModel.Snapshot) -> some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space24) {
            VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                SectionHeader("All Time")
                Totals(snapshot)
            }

            VStack(alignment: .leading, spacing: dimensions.spacing.space16) {
                SectionHeader("Last 16 Weeks")

                ReadingHeatmap(
                    heat: snapshot.heat(for: metric),
                    weeks: Layout.heatWeeks,
                    asOf: .now,
                    highlight: highlight,
                    metric: metric,
                    onSelect: { anchor = $0 }
                )

                Runs(snapshot)

                ReadingChart(
                    sessions: snapshot.recent,
                    scope: $scope,
                    metric: $metric,
                    anchor: $anchor,
                    asOf: .now,
                    earliest: Layout.heatStart,
                    selected: $selected
                )
            }
            .onChange(of: anchor) { selected = nil }

            Group {
                if let bucket = activeBucket(snapshot) {
                    BucketSessions(
                        bucket, sessions: snapshot.recent, details: snapshot.details,
                        blurred: snapshot.blurred, granularity: activeGranularity
                    )
                    .transition(.replace(reduceMotion: reduceMotion))
                }
            }
            .animation(.settle, value: selected)
            .animation(.settle, value: anchor)

        }
    }

    @ViewBuilder
    fileprivate func Totals(_ snapshot: StatsViewModel.Snapshot) -> some View {
        let tiles: [(target: Double, format: (Double) -> String, label: String)] = [
            (Double(snapshot.chaptersAllTime), { "\(Int($0))" }, "Chapters"),
            (Double(snapshot.secondsAllTime), { ReadingFormat.duration(Int($0)) }, "Time Read"),
            (Double(snapshot.pagesAllTime), { "\(Int($0))" }, "Pages"),
        ]

        Group {
            if dynamicTypeSize >= .accessibility1 {
                VStack(spacing: dimensions.spacing.space12) {
                    ForEach(Array(tiles.enumerated()), id: \.offset) { _, tile in
                        Tile(label: tile.label) { Rolling(tile) }
                    }
                }
            } else {
                HStack(spacing: dimensions.spacing.space12) {
                    ForEach(Array(tiles.enumerated()), id: \.offset) { _, tile in
                        Tile(label: tile.label) { Rolling(tile) }
                    }
                }
            }
        }
        .task {
            guard !rolled else { return }
            rolled = true
            guard !reduceMotion else {
                counted = 1
                return
            }
            CountUpHaptic.play(duration: Layout.rollDuration)
            withAnimation(.easeOut(duration: Layout.rollDuration)) {
                counted = 1
                lifted = true
            } completion: {
                withAnimation(.snappy(duration: Layout.snapDuration, extraBounce: 0.3)) {
                    lifted = false
                }
            }
        }
    }

    fileprivate func Rolling(_ tile: (target: Double, format: (Double) -> String, label: String))
        -> some View
    {
        CountingText(value: counted * tile.target, format: tile.format)
    }

    @ViewBuilder
    fileprivate func Runs(_ snapshot: StatsViewModel.Snapshot) -> some View {
        if snapshot.currentRun > 1, snapshot.currentRun < snapshot.heat.count {
            HStack(spacing: dimensions.spacing.space4) {
                Text("^[\(snapshot.currentRun) day](inflect: true) running")
                    .fontWeight(.medium)
                    .foregroundStyle(.secondary)

                Text(verbatim: "·")
                    .foregroundStyle(.muted)

                Text("Read on ^[\(snapshot.heat.count) day](inflect: true)")
                    .foregroundStyle(.muted)
            }
            .font(.caption)
        } else {
            Text("Read on ^[\(snapshot.heat.count) day](inflect: true)")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    fileprivate func Tile(label: String, @ViewBuilder value: () -> some View) -> some View {
        VStack(spacing: dimensions.spacing.space4) {
            value()
                .font(.title3)
                .fontWeight(.bold)

            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, dimensions.spacing.space12)
        .background(
            .primary.opacity(Layout.fillOpacity),
            in: .rect(cornerRadius: dimensions.radius.radius12)
        )
        .scaleEffect(lifted ? Layout.rollLift : 1)
    }

    fileprivate var activeGranularity: Calendar.Component {
        switch scope {
        case .day: selected != nil ? .hour : .day
        case .week: .weekOfYear
        }
    }

    fileprivate func activeBucket(_ snapshot: StatsViewModel.Snapshot) -> ReadingBuckets.Bucket? {
        switch scope {
        case .day:
            if let selected {
                return ReadingBuckets.hourly(snapshot.recent, on: anchor)
                    .first { $0.start == selected }
            }
            return ReadingBuckets.day(snapshot.recent, on: anchor)
        case .week:
            return ReadingBuckets.week(snapshot.recent, weekOf: anchor)
        }
    }

    fileprivate func BucketSessions(
        _ bucket: ReadingBuckets.Bucket, sessions: [ReadingSessionEntry],
        details: [Int64: StatsViewModel.SessionDetail], blurred: Set<Int64>,
        granularity: Calendar.Component
    ) -> some View {
        let rows = ReadingBuckets.sittings(sessions, in: bucket, of: granularity)

        return VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
            VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                SectionHeader(bucketTitle(bucket, granularity: granularity))
                    .contentTransition(.opacity)

                Amount(bucket.value(metric))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())
            }

            if rows.isEmpty {
                Text(emptyMessage(for: granularity))
                    .font(.subheadline)
                    .foregroundStyle(.muted)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, dimensions.spacing.space16)
            } else {
                LazyVStack(spacing: dimensions.spacing.space12) {
                    ForEach(rows) { session in
                        SessionRow(
                            session: session,
                            detail: details[session.id],
                            blurred: blurred.contains(session.seriesId),
                            open: {
                                zoomSource = "session-\(session.id)"
                                detailsOpens += 1
                                route = $0
                            },
                            zoom: ZoomSource(id: "session-\(session.id)", namespace: zoom),
                            read: {
                                reading = ReadingTarget(
                                    seriesId: SeriesRecord.ID(rawValue: session.seriesId),
                                    chapterId: $0.chapterId)
                            }
                        )
                    }
                }
            }
        }
    }

    fileprivate func emptyMessage(for granularity: Calendar.Component) -> String {
        switch granularity {
        case .hour: "No reading in this hour"
        case .weekOfYear: "No reading this week"
        default: "No reading on this day"
        }
    }

    fileprivate func bucketTitle(_ bucket: ReadingBuckets.Bucket, granularity: Calendar.Component)
        -> String
    {
        let calendar = Calendar.current

        switch granularity {
        case .hour:
            return bucket.start.formatted(
                .dateTime.weekday(.abbreviated).day().month(.abbreviated).hour())

        case .weekOfYear:
            guard let interval = calendar.dateInterval(of: .weekOfYear, for: bucket.start) else {
                return ""
            }
            if calendar.isDate(.now, equalTo: bucket.start, toGranularity: .weekOfYear) {
                return "This Week"
            }
            let end = interval.end.addingTimeInterval(-1)
            return (interval.start..<end).formatted(.interval.day().month(.abbreviated))

        default:
            if calendar.isDateInToday(bucket.start) { return "Today" }
            if calendar.isDateInYesterday(bucket.start) { return "Yesterday" }
            return bucket.start.formatted(.dateTime.weekday(.wide).day().month(.abbreviated))
        }
    }

    @ViewBuilder
    fileprivate func Amount(_ count: Int) -> some View {
        switch metric {
        case .pages: Text("^[\(count) page](inflect: true)")
        case .chapters: Text("^[\(count) chapter](inflect: true)")
        }
    }

}

struct ReadingActivitySkeleton: View {
    @Environment(\.dimensions) private var dimensions

    private enum Layout {
        static let fillOpacity = 0.1
        static let tiles = 3
        static let tileHeight: CGFloat = 66
        static let heatmapHeight: CGFloat = 133
        static let runsHeight: CGFloat = 16
        static let runsWidth: CGFloat = 140
        static let chartHeight: CGFloat = 352
    }

    var body: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space24) {
            VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                SectionHeader("All Time")
                    .redacted(reason: .placeholder)

                HStack(spacing: dimensions.spacing.space12) {
                    ForEach(0..<Layout.tiles, id: \.self) { _ in
                        Bar(height: Layout.tileHeight)
                    }
                }
            }

            VStack(alignment: .leading, spacing: dimensions.spacing.space16) {
                SectionHeader("Last 16 Weeks")
                    .redacted(reason: .placeholder)

                Bar(height: Layout.heatmapHeight)

                Bar(height: Layout.runsHeight)
                    .frame(width: Layout.runsWidth)

                Bar(height: Layout.chartHeight)
            }
        }
    }

    private func Bar(height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: dimensions.radius.radius12)
            .fill(.primary.opacity(Layout.fillOpacity))
            .frame(height: height)
    }
}
