//
//  ReadingChart.swift
//  Aletheia
//
//  Created by Angelo Carasig on 10/8/2026.
//

import Charts
import SwiftUI

struct ReadingChart: View {
    let sessions: [ReadingSessionEntry]
    @Binding var scope: Scope
    @Binding var metric: ReadingMetric
    @Binding var anchor: Date
    let asOf: Date
    let earliest: Date
    @Binding var selected: Date?

    @Environment(\.dimensions) private var dimensions
    @Environment(\.calendar) private var calendar

    enum Scope: String, CaseIterable, Identifiable {
        case day
        case week

        var id: Self { self }

        var label: String {
            switch self {
            case .day: "Day"
            case .week: "Week"
            }
        }
    }

    private enum Layout {
        static let chartHeight: CGFloat = 168
        static let readoutHeight: CGFloat = 44
        static let dayBarWidth: CGFloat = 8
        static let weekBarWidth: CGFloat = 34
        static let hourTickStride = 3
        static let radius: CGFloat = 4
        static let dayFloor = 40
        static let weekFloor = 200
        static let dayFloorChapters = 4
        static let weekFloorChapters = 12
        static let unselectedOpacity: Double = 0.4
        static let stepTarget: CGFloat = 44
        static let controlFill: Double = 0.06
        static let ruleGutter: CGFloat = 26
        static let stepDisabled: Double = 0.4
        static let keyWidth: CGFloat = 12
        static let keyHeight: CGFloat = 2
    }

    private struct RenderData {
        let buckets: [ReadingBuckets.Bucket]
        let previousTotal: Int
        let total: Int
        let periodAverage: Int?
        let lifetimeAverage: Int?
        let ceiling: Int
        let domain: ClosedRange<Date>
        let axisValues: [Date]
        let selectedBucket: ReadingBuckets.Bucket?

        init(
            sessions: [ReadingSessionEntry], scope: Scope, metric: ReadingMetric, anchor: Date,
            highlighted: Date?, calendar: Calendar
        ) {
            let buckets: [ReadingBuckets.Bucket]
            let previousTotal: Int
            switch scope {
            case .day:
                buckets = ReadingBuckets.hourly(sessions, on: anchor, calendar: calendar)
                if let day = calendar.date(byAdding: .day, value: -1, to: anchor) {
                    previousTotal = ReadingBuckets.hourly(sessions, on: day, calendar: calendar)
                        .reduce(0) { $0 + $1.value(metric) }
                } else {
                    previousTotal = 0
                }
            case .week:
                buckets = ReadingBuckets.daily(sessions, weekOf: anchor, calendar: calendar)
                if let week = calendar.date(byAdding: .weekOfYear, value: -1, to: anchor) {
                    previousTotal = ReadingBuckets.daily(sessions, weekOf: week, calendar: calendar)
                        .reduce(0) { $0 + $1.value(metric) }
                } else {
                    previousTotal = 0
                }
            }

            let total = buckets.reduce(0) { $0 + $1.value(metric) }
            let active = buckets.map { $0.value(metric) }.filter { $0 > 0 }.sorted()
            let periodAverage: Int?
            if active.isEmpty {
                periodAverage = buckets.isEmpty ? nil : 0
            } else {
                let middle = active.count / 2
                periodAverage =
                    active.count.isMultiple(of: 2)
                    ? (active[middle - 1] + active[middle]) / 2
                    : active[middle]
            }
            let lifetimeAverage = ReadingBuckets.averageActive(
                sessions,
                of: scope == .day ? .hour : .day,
                metric: metric,
                calendar: calendar
            )

            let peak = buckets.map { $0.value(metric) }.max() ?? 0
            let floor =
                metric == .pages
                ? (scope == .day ? Layout.dayFloor : Layout.weekFloor)
                : (scope == .day ? Layout.dayFloorChapters : Layout.weekFloorChapters)
            let references = [periodAverage, lifetimeAverage].compactMap { $0 }.max() ?? 0
            let target = max(peak, floor, references)
            let step = target <= 100 ? 10 : (target <= 500 ? 50 : 100)
            let ceiling = ((target + step - 1) / step) * step

            let unit: Calendar.Component = scope == .day ? .hour : .day
            let domain: ClosedRange<Date>
            if let first = buckets.first?.start, let last = buckets.last?.start,
                let end = calendar.date(byAdding: unit, value: 1, to: last)
            {
                domain = first...end
            } else {
                domain = anchor...anchor
            }

            let axisValues: [Date]
            switch scope {
            case .day:
                axisValues = buckets.indices.filter { $0.isMultiple(of: Layout.hourTickStride) }
                    .map { buckets[$0].start }
            case .week:
                let starts = buckets.map(\.start)
                if let last = starts.last,
                    let end = calendar.date(byAdding: .day, value: 1, to: last)
                {
                    axisValues = starts + [end]
                } else {
                    axisValues = starts
                }
            }
            let selectedBucket = highlighted.flatMap { highlighted in
                buckets.last { $0.start <= highlighted }
            }

            self.buckets = buckets
            self.previousTotal = previousTotal
            self.total = total
            self.periodAverage = periodAverage
            self.lifetimeAverage = lifetimeAverage
            self.ceiling = ceiling
            self.domain = domain
            self.axisValues = axisValues
            self.selectedBucket = selectedBucket
        }
    }

    var body: some View {
        let data = RenderData(
            sessions: sessions,
            scope: scope,
            metric: metric,
            anchor: anchor,
            highlighted: highlighted,
            calendar: calendar
        )

        VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
            Picker("Scope", selection: $scope) {
                ForEach(Scope.allCases) { scope in
                    Text(scope.label).tag(scope)
                }
            }
            .pickerStyle(.segmented)

            Stepper

            Readout(data)

            Chart(data)

            Legend(data)
        }
        .animation(.settle, value: scope)
        .animation(.settle, value: anchor)
        .animation(.settle, value: selected)
        .onChange(of: scope) {
            selected = nil
            anchor = asOf
        }
        .onChange(of: metric) { selected = nil }
        .sensoryFeedback(.selection, trigger: data.selectedBucket?.start)
    }

    // MARK: Period

    private var Stepper: some View {
        GlassEffectContainer(spacing: dimensions.spacing.space12) {
            HStack(spacing: dimensions.spacing.space12) {
                Step("chevron.left", enabled: canGoBack) { shift(by: -1) }

                Text(periodLabel)
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .frame(maxWidth: .infinity)
                    .contentTransition(.numericText())

                Step("chevron.right", enabled: canGoForward) { shift(by: 1) }
            }
        }
        .font(.subheadline)
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .sensoryFeedback(.selection, trigger: anchor)
    }

    @ViewBuilder
    private func Step(_ glyph: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        let icon = Image(systemName: glyph)
            .foregroundStyle(enabled ? AnyShapeStyle(.secondary) : AnyShapeStyle(Palette.muted))
            .frame(width: Layout.stepTarget, height: Layout.stepTarget)

        if enabled {
            icon
                .glassEffect(.regular.interactive(), in: .circle)
                .contentShape(.circle)
                .tappable(action: action)
                .transition(.opacity)
        } else {
            icon
                .opacity(Layout.stepDisabled)
                .accessibilityHidden(true)
        }
    }

    private func shift(by amount: Int) {
        guard let moved = calendar.date(byAdding: component, value: amount, to: anchor) else {
            return
        }
        selected = nil
        anchor = moved
    }

    private var component: Calendar.Component { scope == .day ? .day : .weekOfYear }

    private var canGoBack: Bool {
        guard let previous = calendar.date(byAdding: component, value: -1, to: anchor),
            let target = calendar.dateInterval(of: component, for: previous)?.start,
            let floor = calendar.dateInterval(of: component, for: earliest)?.start
        else { return false }
        return target >= floor
    }

    private var canGoForward: Bool {
        guard let next = calendar.date(byAdding: component, value: 1, to: anchor),
            let target = calendar.dateInterval(of: component, for: next)?.start,
            let present = calendar.dateInterval(of: component, for: asOf)?.start
        else { return false }
        return target <= present
    }

    private var periodLabel: String {
        switch scope {
        case .day:
            if calendar.isDateInToday(anchor) { return "Today" }
            if calendar.isDateInYesterday(anchor) { return "Yesterday" }
            return anchor.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
        case .week:
            guard let interval = calendar.dateInterval(of: .weekOfYear, for: anchor) else {
                return ""
            }
            if calendar.isDate(asOf, equalTo: anchor, toGranularity: .weekOfYear) {
                return "This Week"
            }
            let end = interval.end.addingTimeInterval(-1)
            return (interval.start..<end).formatted(.interval.day().month(.abbreviated))
        }
    }

    // MARK: Readout

    private func Readout(_ data: RenderData) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                Headline(data)
                    .font(.title2)
                    .fontWeight(.bold)
                    .contentTransition(.numericText())

                Detail(data)
                    .font(.caption)
                    .foregroundStyle(.muted)
            }

            Spacer(minLength: dimensions.spacing.space12)

            Menu {
                Picker("Metric", selection: $metric) {
                    ForEach(ReadingMetric.allCases) { option in
                        Text(option.label).tag(option)
                    }
                }
            } label: {
                HStack(spacing: dimensions.spacing.space4) {
                    Text(metric.label)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption2)
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .padding(.horizontal, dimensions.spacing.space12)
                .padding(.vertical, dimensions.spacing.space8)
                .background(.primary.opacity(Layout.controlFill), in: .capsule)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .accessibilityLabel("Metric")
            .accessibilityValue(metric.label)
        }
        .frame(height: Layout.readoutHeight, alignment: .topLeading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(.settle, value: data.selectedBucket)
    }

    private func Headline(_ data: RenderData) -> some View {
        Amount(data.total)
    }

    @ViewBuilder
    private func Amount(_ count: Int) -> some View {
        switch metric {
        case .pages: Text("^[\(count) page](inflect: true)")
        case .chapters: Text("^[\(count) chapter](inflect: true)")
        }
    }

    private func Detail(_ data: RenderData) -> some View {
        WindowDetail(data)
    }

    @ViewBuilder
    private func WindowDetail(_ data: RenderData) -> some View {
        let seconds = data.buckets.reduce(0) { $0 + $1.seconds }

        if data.previousTotal > 0 {
            HStack(spacing: dimensions.spacing.space4) {
                Text(data.total >= data.previousTotal ? "up from" : "down from")
                Amount(data.previousTotal)
                Text("the \(previousName) before")
            }
        } else if data.total > 0 {
            EmptyView()
        } else if seconds > 0 {
            Text("\(ReadingFormat.duration(seconds)) read")
        } else {
            Text("No reading")
        }
    }

    private var previousName: String { scope == .day ? "day" : "week" }

    private func bucketLabel(_ bucket: ReadingBuckets.Bucket) -> String {
        switch scope {
        case .day: bucket.start.formatted(.dateTime.hour())
        case .week: bucket.start.formatted(.dateTime.weekday(.wide).day().month(.abbreviated))
        }
    }

    @ViewBuilder
    private func Legend(_ data: RenderData) -> some View {
        if data.periodAverage != nil || data.lifetimeAverage != nil {
            VStack(spacing: dimensions.spacing.space4) {
                if data.periodAverage != nil {
                    switch scope {
                    case .day: Key(colour: Palette.success, label: "Typical Hour")
                    case .week: Key(colour: Palette.success, label: "Typical Day")
                    }
                }

                if data.lifetimeAverage != nil {
                    switch scope {
                    case .day: Key(colour: Palette.warning, label: "Average Hour, Last 16 Weeks")
                    case .week: Key(colour: Palette.warning, label: "Average Day, Last 16 Weeks")
                    }
                }
            }
            .font(.caption)
        }
    }

    private func Key(colour: Color, label: LocalizedStringKey) -> some View {
        HStack(spacing: dimensions.spacing.space8) {
            Capsule()
                .fill(colour)
                .frame(width: Layout.keyWidth, height: Layout.keyHeight)

            Text(label)
                .foregroundStyle(.secondary)

            Spacer(minLength: 0)
        }
    }

    private func RuleValue(_ value: Int, colour: Color) -> some View {
        Text("\(value)")
            .font(.caption2)
            .fontWeight(.semibold)
            .foregroundStyle(colour)
            .contentTransition(.numericText())
    }

    // MARK: Chart

    private func Chart(_ data: RenderData) -> some View {
        Charts.Chart {
            ForEach(data.buckets) { bucket in
                if bucket.value(metric) > 0 {
                    BarMark(
                        x: .value("When", bucket.start, unit: unit),
                        y: .value(metric.label, bucket.value(metric)),
                        width: .fixed(barWidth)
                    )
                    .clipShape(.rect(cornerRadius: Layout.radius))
                    .foregroundStyle(Palette.brand)
                    .opacity(
                        highlighted == nil || data.selectedBucket?.id == bucket.id
                            ? 1 : Layout.unselectedOpacity
                    )
                }
            }

            if let periodAverage = data.periodAverage {
                RuleMark(y: .value("Typical", periodAverage))
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 3]))
                    .foregroundStyle(Palette.success)
                    .annotation(
                        position: .trailing, alignment: .center, spacing: dimensions.spacing.space4
                    ) {
                        RuleValue(periodAverage, colour: Palette.success)
                    }
            }

            if let lifetimeAverage = data.lifetimeAverage {
                RuleMark(y: .value("16-week average", lifetimeAverage))
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [2, 3]))
                    .foregroundStyle(Palette.warning)
                    .annotation(
                        position: .trailing, alignment: .center, spacing: dimensions.spacing.space4
                    ) {
                        RuleValue(lifetimeAverage, colour: Palette.warning)
                    }
            }

            if let bucket = data.selectedBucket, bucket.value(metric) > 0 {
                BarMark(
                    x: .value("When", bucket.start, unit: unit),
                    y: .value(metric.label, bucket.value(metric)),
                    width: .fixed(barWidth),
                    stacking: .unstacked
                )
                .foregroundStyle(.clear)
                .accessibilityHidden(true)
                .annotation(position: .top, overflowResolution: .init(x: .fit, y: .disabled)) {
                    VStack(spacing: 0) {
                        Amount(bucket.value(metric))
                            .font(.caption)
                            .fontWeight(.semibold)

                        Text(bucketLabel(bucket))
                            .font(.caption2)
                            .foregroundStyle(.muted)
                    }
                    .padding(.horizontal, dimensions.spacing.space8)
                    .padding(.vertical, dimensions.spacing.space4)
                    .background(.surface, in: .rect(cornerRadius: dimensions.radius.radius8))
                    .overlay {
                        RoundedRectangle(cornerRadius: dimensions.radius.radius8)
                            .strokeBorder(.border, lineWidth: 1)
                    }
                }
            }
        }
        .chartXScale(domain: data.domain)
        .chartYScale(domain: 0...data.ceiling)
        .chartXSelection(value: selection(data))
        .chartGesture { proxy in
            SpatialTapGesture()
                .onEnded { proxy.selectXValue(at: $0.location.x) }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: [0, data.ceiling / 2, data.ceiling]) {
                AxisGridLine().foregroundStyle(.quaternary)
                AxisValueLabel()
                    .font(.caption2)
                    .foregroundStyle(.muted)
            }
        }
        .chartXAxis {
            AxisMarks(values: data.axisValues) { value in
                AxisValueLabel(centered: scope == .week) {
                    if let date = value.as(Date.self), labelled(date, data: data) {
                        Text(axisLabel(date))
                            .font(.caption2)
                            .foregroundStyle(
                                isToday(date) ? AnyShapeStyle(.secondary) : AnyShapeStyle(.muted))
                    }
                }
            }
        }
        .frame(height: Layout.chartHeight)
        .padding(.trailing, Layout.ruleGutter)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(.quaternary)
                .frame(height: 1)
        }
        .overlay {
            if data.buckets.allSatisfy(\.isEmpty) {
                Text("No reading")
                    .font(.subheadline)
                    .foregroundStyle(.muted)
            }
        }
    }

    private var highlighted: Date? {
        switch scope {
        case .day: selected
        case .week: calendar.dateInterval(of: .day, for: anchor)?.start
        }
    }

    private func selection(_ data: RenderData) -> Binding<Date?> {
        Binding(
            get: { highlighted },
            set: { value in
                guard let value, let bucket = data.buckets.last(where: { $0.start <= value }) else {
                    if scope == .day { selected = nil }
                    return
                }

                switch scope {
                case .week: anchor = bucket.start
                case .day: selected = bucket.start == selected ? nil : bucket.start
                }
            }
        )
    }

    private var unit: Calendar.Component { scope == .day ? .hour : .day }

    private var barWidth: CGFloat { scope == .day ? Layout.dayBarWidth : Layout.weekBarWidth }

    private func labelled(_ date: Date, data: RenderData) -> Bool {
        scope == .day || data.buckets.contains { $0.start == date }
    }

    private func axisLabel(_ date: Date) -> String {
        switch scope {
        case .day: date.formatted(.dateTime.hour())
        case .week: String(date.formatted(.dateTime.weekday(.abbreviated)).prefix(2))
        }
    }

    private func isToday(_ date: Date) -> Bool {
        calendar.isDate(date, inSameDayAs: asOf)
    }
}
