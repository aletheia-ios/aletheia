//
//  ReadHistoryRhythm.swift
//  Aletheia
//
//  Created by Angelo Carasig on 9/10/2026.
//

import Charts
import SwiftUI

struct ReadHistoryRhythm: View {
    let rhythm: [ReadHistoryViewModel.Bucket]
    let heat: [Int: Int]
    let days: [ReadHistoryViewModel.Day]
    let summary: ReadHistoryViewModel.Summary
    let progress: Double
    let lifted: Bool

    @Environment(\.dimensions) private var dimensions

    @State private var mode = Mode.bars
    @State private var width: CGFloat = 0
    @State private var selected: Date?

    private enum Mode: Hashable {
        case bars
        case calendar
    }

    private enum Layout {
        static let chartHeight: CGFloat = 140
        static let barWidth: CGFloat = 6
        static let barRadius: CGFloat = 3
        static let minimumCeiling = 30.0
        static let minimumWeeks = 5
        static let fillOpacity: Double = 0.05
        static let gridOpacity: Double = 0.1
        static let secondsPerMinute = 60.0
        static let wholeChapter = 1.5
        static let rollLift: CGFloat = 1.05
    }

    private var quiet: Bool { rhythm.allSatisfy { $0.seconds == 0 } }

    var body: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space16) {
            SectionHeader(title: "Rhythm") {
                Picker("Rhythm view", selection: $mode) {
                    Label("Chart", systemImage: "chart.bar.fill").tag(Mode.bars)
                    Label("Calendar", systemImage: "calendar").tag(Mode.calendar)
                }
                .pickerStyle(.segmented)
                .labelStyle(.iconOnly)
                .fixedSize()
                .sensoryFeedback(.selection, trigger: mode)
            }

            Group {
                switch mode {
                case .bars: Bars
                case .calendar: Heatmap
                }
            }
            .onGeometryChange(for: CGFloat.self) {
                $0.size.width
            } action: {
                width = $0
            }
            .overlay {
                if quiet, mode == .bars {
                    Text("No reading in the last \(ReadHistoryViewModel.window / 7) weeks")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, dimensions.spacing.space12)
                        .padding(.vertical, dimensions.spacing.space8)
                        .background(.regularMaterial, in: .capsule)
                }
            }

            Grid(
                horizontalSpacing: dimensions.spacing.space8,
                verticalSpacing: dimensions.spacing.space8
            ) {
                GridRow {
                    PerSession
                    PerChapter
                }
                GridRow {
                    Longest
                    DaysRead
                }
            }
        }
    }

    private var Bars: some View {
        let peak = Double(rhythm.map(\.seconds).max() ?? 0) / Layout.secondsPerMinute
        let ceiling = max(peak, Layout.minimumCeiling)

        return Chart(rhythm) { bucket in
            BarMark(
                x: .value("Day", bucket.date, unit: .day),
                y: .value("Minutes", Double(bucket.seconds) / Layout.secondsPerMinute * progress),
                width: .fixed(Layout.barWidth)
            )
            .cornerRadius(Layout.barRadius)
            .foregroundStyle(Palette.brand)
        }
        .chartYScale(domain: 0...ceiling)
        .chartXAxis {
            AxisMarks(values: .stride(by: .weekOfYear)) {
                AxisValueLabel(format: .dateTime.day().month(.abbreviated))
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) {
                AxisGridLine().foregroundStyle(.primary.opacity(Layout.gridOpacity))
                AxisValueLabel()
            }
        }
        .frame(height: Layout.chartHeight)
        .accessibilityLabel("Minutes read per day")
    }

    private var Heatmap: some View {
        let calendar = Calendar.current

        return VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
            ReadingHeatmap(
                heat: heat,
                weeks: max(Layout.minimumWeeks, ReadingHeatmap.weeks(fitting: width)),
                asOf: .now,
                highlight: selected.flatMap { calendar.dateInterval(of: .day, for: $0) },
                metric: .pages,
                onSelect: { date in
                    let same = selected.map { calendar.isDate($0, inSameDayAs: date) } ?? false
                    selected = same ? nil : date
                }
            )

            readout
                .font(.caption)
                .contentTransition(.numericText())
                .animation(.snappy, value: selected)
        }
        .opacity(progress)
        .sensoryFeedback(.selection, trigger: selected)
    }

    private var readout: Text {
        guard let selected else {
            return Text("Tap a day for details").foregroundStyle(.muted)
        }

        let label = Text(ReadingFormat.dayLabel(for: selected.localDayKey)).fontWeight(.semibold)

        guard let day = days.first(where: { $0.id == selected.localDayKey }) else {
            return Text("\(label) · Nothing read").foregroundStyle(.secondary)
        }

        let pages = day.sessions.reduce(0) { $0 + $1.pages }
        let chapters = day.sessions.reduce(0) { $0 + $1.finished.count }

        return Text(
            "\(label) · \(ReadingFormat.duration(day.seconds)) · ^[\(pages) page](inflect: true) · ^[\(chapters) chapter](inflect: true)"
        )
        .foregroundStyle(.secondary)
    }

    private var PerSession: some View {
        let sessions = max(summary.sessions, 1)
        let perSession = Double(summary.chapters) / Double(sessions)

        return Insight(label: "Per session", seconds: summary.seconds / sessions) {
            if summary.chapters == 0 {
                Text("^[\(summary.pages / sessions) page](inflect: true)")
            } else if perSession < Layout.wholeChapter {
                Text("About 1 chapter")
            } else {
                Text("About \(Int(perSession.rounded())) chapters")
            }
        }
    }

    @ViewBuilder
    private var PerChapter: some View {
        if summary.chapters > 0 {
            Insight(label: "Per chapter", seconds: summary.seconds / summary.chapters) {
                Text("^[\(summary.chapters) chapter](inflect: true) so far")
            }
        } else {
            Insight(label: "Per chapter", value: Text(verbatim: "-")) {
                Text("No chapter finished yet")
            }
        }
    }

    private var Longest: some View {
        Insight(label: "Longest", seconds: summary.longest?.seconds ?? 0) {
            if let longest = summary.longest {
                let day = ReadingFormat.dayLabel(for: longest.startedDate.localDayKey)

                if longest.finished.isEmpty {
                    Text("\(day) · ^[\(longest.pages) page](inflect: true)")
                } else {
                    Text("\(day) · ^[\(longest.finished.count) chapter](inflect: true)")
                }
            }
        }
    }

    private var DaysRead: some View {
        Insight(
            label: "Days read",
            value: CountingText(value: Double(summary.daysRead) * progress) {
                "\(Int($0.rounded()))"
            }
        ) {
            if summary.streak > 1 {
                Text("\(summary.streak)-day streak")
            } else if let last = summary.last, Calendar.current.isDateInToday(last) {
                Text("Read today")
            } else if let last = summary.last {
                TimelineView(.everyMinute) { _ in
                    Text("Last read \(last, format: .relative(presentation: .named))")
                }
            }
        }
    }

    private func Insight(label: String, seconds: Int, @ViewBuilder detail: () -> some View)
        -> some View
    {
        Insight(
            label: label,
            value: CountingText(value: Double(seconds) * progress) {
                ReadingFormat.duration(Int($0.rounded()))
            },
            detail: detail
        )
    }

    private func Insight(
        label: String,
        value: some View,
        @ViewBuilder detail: () -> some View
    ) -> some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.muted)

            value
                .font(.title3)
                .fontWeight(.semibold)
                .monospacedDigit()

            detail()
                .font(.caption2)
                .foregroundStyle(.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(dimensions.spacing.space12)
        .background(
            .primary.opacity(Layout.fillOpacity),
            in: .rect(cornerRadius: dimensions.radius.radius12)
        )
        .scaleEffect(lifted ? Layout.rollLift : 1)
    }
}
