//
//  InsightsPageView.swift
//  Aletheia
//
//  Created by Angelo Carasig on 9/10/2026.
//

import SwiftUI
import Tagged
import UIKit

struct InsightsPage: Identifiable {
    enum Kind {
        case intro
        case insight
        case summary
    }

    enum Big {
        case count(Double, (Int) -> String)
        case text(String)
    }

    struct Tone {
        let background: Color
        let ink: Color
    }

    struct Line {
        let label: Text
        let value: String
        let detail: Text
    }

    struct Timeline {
        struct Mark {
            let label: Text
            let date: Date
        }

        let start: Mark
        let end: Mark
        let gap: Text
        let precise: Bool
    }

    enum Visual {
        case rows([InsightsViewModel.Neighbour])
        case timeline(Timeline)
        case ruler(hours: [Int], window: InsightsViewModel.Habit.Window)
    }

    let id: Int
    let kind: Kind
    let tone: Tone
    let lead: Text
    let big: Big
    let tail: Text
    let line: Line?
    let visual: Visual?
}

enum InsightsPaper {
    static let paper = Color(red: 0.96, green: 0.94, blue: 0.9)
    static let printed = Color(red: 0.12, green: 0.11, blue: 0.1)
}

struct InsightsPageView: View {
    let page: InsightsPage
    let series: DetailsComposer.Series
    let seriesId: SeriesRecord.ID
    let width: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var shown = false

    private enum Layout {
        static let margin: CGFloat = 28
        static let bigSize: CGFloat = 104
        static let titleSize: CGFloat = 72
        static let bigScale: CGFloat = 0.35
        static let count: TimeInterval = 1.1
        static let wave: TimeInterval = 1.3
        static let breath: TimeInterval = 1.2
        static let leadDelay: Double = 0.05
        static let bigDelay: Double = 0.3
        static let tailDelay: Double = 0.65
        static let visualDelay: Double = 0.85
        static let hintBottom: CGFloat = 12
        static let rowStagger: Double = 0.07
        static let rowHeight: CGFloat = 46
        static let rowSpacing: CGFloat = 6
        static let rowRadius: CGFloat = 12
        static let rowFill: Double = 0.62
        static let rowEdge: Double = 0.1
        static let rowDim: Double = 0.92
        static let placeWidth: CGFloat = 50
        static let thumbWidth: CGFloat = 26
        static let thumbHeight: CGFloat = 36
        static let thumbSample = CGSize(width: thumbWidth, height: thumbHeight)
        static let thumbRadius: CGFloat = 5
        static let shadowOpacity: Double = 0.45
        static let shadowRadius: CGFloat = 12
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Spacer()

            if page.kind == .intro {
                InsightsCover(
                    url: series.cover, referer: series.referer, slug: series.sourceSlug, shown: shown)
                    .padding(.bottom, 12)
            }

            page.lead
                .font(.title2)
                .fontWeight(.bold)
                .modifier(Rise(shown: shown, delay: Layout.leadDelay))

            Headline

            if page.kind != .intro {
                page.tail
                    .font(.title3)
                    .fontWeight(.semibold)
                    .modifier(Rise(shown: shown, delay: Layout.tailDelay))
            }

            Visual
                .padding(.top, 6)

            Spacer()
            Spacer()
        }
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(Layout.shadowOpacity), radius: Layout.shadowRadius)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Layout.margin)
        .overlay(alignment: .bottomTrailing) {
            if page.kind == .intro {
                page.tail
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(.white.opacity(0.8))
                    .phaseAnimator([1, 0.5]) { content, opacity in
                        content.opacity(opacity)
                    } animation: { _ in
                        .easeInOut(duration: Layout.breath)
                    }
                    .modifier(Rise(shown: shown, delay: Layout.tailDelay + Layout.wave))
                    .padding(.horizontal, Layout.margin)
                    .padding(.bottom, Layout.hintBottom)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("insights.page")
        .onAppear { shown = true }
    }

    @ViewBuilder
    private var Visual: some View {
        switch page.visual {
        case .rows(let rows) where rows.count > 1:
            Rows(rows)
        case .timeline(let timeline):
            InsightsTimeline(timeline: timeline, tone: page.tone, shown: shown, delay: Layout.visualDelay)
                .padding(.top, 12)
        case .ruler(let hours, let window):
            InsightsRuler(
                hours: hours, window: window, tone: page.tone, width: width - Layout.margin * 2, shown: shown,
                delay: Layout.visualDelay
            )
            .padding(.top, 12)
        default:
            EmptyView()
        }
    }

    @ViewBuilder
    private var Headline: some View {
        let size = page.kind == .intro ? Layout.titleSize : Layout.bigSize

        switch page.big {
        case .count(let value, let format):
            CountingText(value: shown ? value : 0) { format(Int($0.rounded())) }
                .animation(.easeOut(duration: Layout.count).delay(Layout.bigDelay), value: shown)
                .font(.system(size: size, weight: .black, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(Layout.bigScale)
                .scaleEffect(shown ? 1 : 0.6, anchor: .leading)
                .opacity(shown ? 1 : 0)
                .animation(.spring(duration: 0.55, bounce: 0.4).delay(Layout.bigDelay), value: shown)
        case .text(let text):
            Text(text)
                .font(
                    .system(
                        size: Self.fitted(text, size: size, in: width - Layout.margin * 2),
                        weight: .black, design: .rounded)
                )
                .minimumScaleFactor(Layout.bigScale)
                .textRenderer(InsightsReveal(progress: shown ? 1 : 0, motion: !reduceMotion))
                .animation(.easeOut(duration: Layout.wave).delay(Layout.bigDelay), value: shown)
        }
    }

    private func Rows(_ rows: [InsightsViewModel.Neighbour]) -> some View {
        let others = rows.filter { $0.id != seriesId.rawValue }.map(\.id)

        return VStack(spacing: Layout.rowSpacing) {
            ForEach(rows) { row in
                let mine = row.id == seriesId.rawValue
                let order = mine ? others.count + 2 : others.firstIndex(of: row.id) ?? 0

                HStack(spacing: 12) {
                    Text(ReadingFormat.ordinal(row.place))
                        .font(.subheadline)
                        .fontWeight(.bold)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .frame(width: Layout.placeWidth, alignment: .leading)

                    CoverImage(
                        url: row.cover, sourceID: row.sourceId, decode: .fill(Layout.thumbSample)
                    )
                    .frame(width: Layout.thumbWidth, height: Layout.thumbHeight)
                    .obscured(row.blurred)
                    .clipShape(.rect(cornerRadius: Layout.thumbRadius))

                    Text(row.blurred ? BrailleText.encode(row.title) : row.title)
                        .font(.subheadline)
                        .fontWeight(mine ? .bold : .medium)
                        .lineLimit(1)
                        .accessibilityLabel(row.blurred ? Text("Blurred series") : Text(row.title))

                    Spacer(minLength: 0)

                    if let seconds = row.seconds {
                        Text(ReadingFormat.duration(seconds))
                            .font(.caption)
                            .fontWeight(.semibold)
                            .monospacedDigit()
                    } else if let added = row.added {
                        Text(added.formatted(.dateTime.day().month(.abbreviated)))
                            .font(.caption)
                            .fontWeight(.semibold)
                    }
                }
                .padding(.horizontal, 12)
                .frame(height: Layout.rowHeight)
                .foregroundStyle(mine ? page.tone.ink : .white)
                .background(
                    mine ? page.tone.background : .black.opacity(Layout.rowFill),
                    in: .rect(cornerRadius: Layout.rowRadius)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: Layout.rowRadius)
                        .strokeBorder(.white.opacity(mine ? 0 : Layout.rowEdge))
                }
                .opacity(shown ? (mine ? 1 : Layout.rowDim) : 0)
                .offset(x: shown || reduceMotion ? 0 : (mine ? -width : width / 2))
                .animation(
                    .spring(duration: 0.6, bounce: mine ? 0.3 : 0.12)
                        .delay(Layout.visualDelay + Layout.rowStagger * Double(order)),
                    value: shown)
            }
        }
    }

    private static func fitted(_ text: String, size: CGFloat, in available: CGFloat) -> CGFloat {
        let base = UIFont.systemFont(ofSize: size, weight: .black)
        let font = base.fontDescriptor.withDesign(.rounded).map { UIFont(descriptor: $0, size: size) } ?? base
        let widest =
            text.split(whereSeparator: \.isWhitespace)
            .map { (String($0) as NSString).size(withAttributes: [.font: font]).width }
            .max() ?? 0
        guard available > 0, widest > available else { return size }
        return max(size * available / widest, size * Layout.bigScale)
    }
}

private struct Rise: ViewModifier {
    let shown: Bool
    let delay: Double

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : 24)
            .animation(.spring(duration: 0.5, bounce: 0.25).delay(delay), value: shown)
    }
}
