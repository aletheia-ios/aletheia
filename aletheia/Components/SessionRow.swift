//
//  SessionRow.swift
//  aletheia
//
//  Created by Angelo Carasig on 9/8/2026.
//

import SwiftUI
import Tagged

struct SessionRow: View {
    let session: ReadingSessionEntry
    var detail: StatsViewModel.SessionDetail?
    var blurred = false
    let open: (SeriesEntry) -> Void
    var zoom: ZoomSource?

    @Environment(\.dimensions) private var dimensions
    @Environment(\.compositor) private var compositor

    private enum Layout {
        static let barHeight: CGFloat = 4
        static let barGap: CGFloat = 2
    }

    var body: some View {
        if session.alive {
            Card
                .tappable { open(.library(SeriesRecord.ID(rawValue: session.seriesId))) }
        } else {
            Card
        }
    }

    @ViewBuilder
    private var Card: some View {
        let card = SeriesCard(
            title: blurred ? BrailleText.encode(session.seriesTitle) : session.seriesTitle,
            cover: compositor.assets.local(for: session.path) ?? session.cover,
            authors: blurred ? nil : detail?.authors,
            obscured: blurred,
            dimmed: !session.alive,
            zoom: zoom
        ) {
            Footer
        }

        if blurred {
            card
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Blurred series")
        } else {
            card
        }
    }

    private var finished: [Double] { detail?.finished ?? [] }
    private var total: Int { detail?.totalChapters ?? 0 }

    private var Footer: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
            HStack(spacing: dimensions.spacing.space4) {
                Text(
                    session.chaptersRead > 0
                        ? "\(session.chaptersRead) finished"
                        : "^[\(session.pagesRead) page](inflect: true)"
                )
                .textCase(.uppercase)
                .font(.caption2)
                .fontWeight(.bold)
                .foregroundStyle(Palette.Tone.brand.text)
                .padding(.horizontal, dimensions.spacing.space8)
                .padding(.vertical, dimensions.spacing.space2)
                .background(Palette.Tone.brand.subtle, in: .capsule)

                Spacer(minLength: dimensions.spacing.space4)

                Text(
                    "\(Image(systemName: "clock")) \(session.startedDate.formatted(date: .omitted, time: .shortened)) \(Text(verbatim: "·").foregroundStyle(.tertiary)) \(ReadingFormat.duration(session.seconds))"
                )
                .font(.caption)
                .fontWeight(.medium)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }

            if let last = finished.last, total > 0 {
                HStack(spacing: dimensions.spacing.space8) {
                    Progress

                    Text("Ch. \(ReadingFormat.number(last)) of \(total)")
                        .font(.caption2)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var Progress: some View {
        let count = Double(total)
        let start = min(max((finished.first ?? 1) - 1, 0) / count, 1)
        let end = min((finished.last ?? 0) / count, 1)

        return Canvas { context, size in
            let sessionX = size.width * start
            let readWidth = max(sessionX - Layout.barGap, 0)
            let track = CGRect(origin: .zero, size: size)
            let readRect = CGRect(x: 0, y: 0, width: readWidth, height: size.height)
            let sessionRect = CGRect(
                x: sessionX, y: 0, width: max(size.width * end - sessionX, size.height),
                height: size.height)

            context.fill(Capsule().path(in: track), with: .style(.quaternary))
            if readWidth > 0 {
                context.fill(Capsule().path(in: readRect), with: .style(.primary))
            }
            context.fill(Capsule().path(in: sessionRect), with: .color(Palette.Tone.brand.text))
        }
        .frame(height: Layout.barHeight)
        .accessibilityHidden(true)
    }
}
