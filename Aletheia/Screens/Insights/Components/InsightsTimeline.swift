//
//  InsightsTimeline.swift
//  Aletheia
//
//  Created by Angelo Carasig on 9/10/2026.
//

import SwiftUI

struct InsightsTimeline: View {
    let timeline: InsightsPage.Timeline
    let tone: InsightsPage.Tone
    let shown: Bool
    let delay: Double

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Layout {
        static let stubWidth: CGFloat = 158
        static let overlap: CGFloat = -18
        static let drop: CGFloat = 18
        static let rise: CGFloat = 40
        static let startTilt: Double = -5
        static let endTilt: Double = 4
        static let stampTilt: Double = -8
        static let stampScale: CGFloat = 2.2
        static let stampX: CGFloat = 18
        static let stampY: CGFloat = 28
        static let punch: CGFloat = 7
        static let punches = 7
        static let follow: Double = 0.18
        static let stampDelay: Double = 0.45
    }

    var body: some View {
        let accent = tone.ink == .white ? tone.background : InsightsPaper.printed

        HStack(alignment: .top, spacing: Layout.overlap) {
            Stub(timeline.start, tilt: Layout.startTilt, accent: accent, at: delay)
            Stub(timeline.end, tilt: Layout.endTilt, accent: accent, at: delay + Layout.follow)
                .overlay(alignment: .bottomTrailing) {
                    Stamp(accent: accent)
                        .offset(x: Layout.stampX, y: Layout.stampY)
                }
                .offset(y: Layout.drop)
        }
        .padding(.bottom, Layout.drop + Layout.stampY)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func Stub(
        _ mark: InsightsPage.Timeline.Mark, tilt: Double, accent: Color, at time: Double
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            mark.label
                .textCase(.uppercase)
                .font(.system(.caption2, design: .monospaced))
                .fontWeight(.heavy)
                .foregroundStyle(accent)
            Text(day(mark.date))
                .textCase(.uppercase)
                .font(.system(.title3, design: .monospaced))
                .fontWeight(.heavy)
            Text(detail(mark.date))
                .font(.system(.caption, design: .monospaced))
                .opacity(0.6)
        }
        .foregroundStyle(InsightsPaper.printed)
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(width: Layout.stubWidth, alignment: .leading)
        .background(InsightsPaper.paper, in: .rect(cornerRadius: 10))
        .overlay(alignment: .trailing) { Punches }
        .rotationEffect(.degrees(shown ? tilt : 0))
        .offset(y: shown || reduceMotion ? 0 : Layout.rise)
        .opacity(shown ? 1 : 0)
        .shadow(color: .black.opacity(0.45), radius: 14, y: 8)
        .animation(.spring(duration: 0.6, bounce: 0.35).delay(time), value: shown)
    }

    private var Punches: some View {
        VStack(spacing: 5) {
            ForEach(0..<Layout.punches, id: \.self) { _ in
                Circle()
                    .fill(.black.opacity(0.85))
                    .frame(width: Layout.punch, height: Layout.punch)
            }
        }
        .offset(x: Layout.punch / 2)
    }

    private func Stamp(accent: Color) -> some View {
        timeline.gap
            .textCase(.uppercase)
            .font(.system(.caption, design: .monospaced))
            .fontWeight(.black)
            .foregroundStyle(accent)
            .fixedSize()
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(InsightsPaper.paper, in: .rect(cornerRadius: 6))
            .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(accent, lineWidth: 2) }
            .rotationEffect(.degrees(Layout.stampTilt))
            .scaleEffect(shown || reduceMotion ? 1 : Layout.stampScale)
            .opacity(shown ? 1 : 0)
            .animation(
                .spring(duration: 0.35, bounce: 0.2).delay(
                    delay + Layout.follow + Layout.stampDelay),
                value: shown)
    }

    private func day(_ date: Date) -> String {
        let spansYears = !Calendar.current.isDate(
            timeline.start.date, equalTo: timeline.end.date, toGranularity: .year)
        return spansYears
            ? date.formatted(.dateTime.day().month(.abbreviated).year())
            : date.formatted(.dateTime.day().month(.abbreviated))
    }

    private func detail(_ date: Date) -> String {
        timeline.precise
            ? date.formatted(.dateTime.hour().minute())
            : date.formatted(.dateTime.weekday(.abbreviated))
    }
}
