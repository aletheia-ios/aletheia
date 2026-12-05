//
//  SessionRow.swift
//  Aletheia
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
    var read: ((ContinueTarget) -> Void)?

    @Environment(\.dimensions) private var dimensions
    @Environment(\.compositor) private var compositor

    private enum Layout {
        static let barHeight: CGFloat = 4
        static let barGap: CGFloat = 2
    }

    var body: some View {
        if session.alive {
            let entry = SeriesEntry.library(SeriesRecord.ID(rawValue: session.seriesId))
            Card
                .tappable { open(entry) }
                .contextMenu {
                    if let read, let chapter = detail?.chapter {
                        ReadChapterButton(target: chapter) { read(chapter) }
                    }
                    Button("Show Details", systemImage: "info.circle") { open(entry) }
                }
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
            zoom: zoom,
            sourceID: session.sourceId
        ) {
            Caption
        } footer: {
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

    @ViewBuilder
    private var Caption: some View {
        CardTag(
            Text(
                session.chaptersRead > 0
                    ? "\(session.chaptersRead) finished"
                    : "^[\(session.pagesRead) page](inflect: true)"
            ),
            tone: .brand)

        CardTag(
            Text(
                "\(Image(systemName: "clock")) \(session.startedDate.formatted(date: .omitted, time: .shortened))"
            ))

        Spacer(minLength: 0)

        CardTag(
            Text("\(Image(systemName: "hourglass")) \(ReadingFormat.sitting(session.seconds))"),
            tone: .warning,
            uppercase: false)
    }

    @ViewBuilder
    private var Footer: some View {
        let count = Double(total)

        if total > 0, let last = finished.last {
            HStack(spacing: dimensions.spacing.space8) {
                Progress(from: max((finished.first ?? 1) - 1, 0) / count, to: last / count)

                Text(
                    "\(Text("Ch. \(ReadingFormat.number(last))").foregroundStyle(.primary)) of \(total)"
                )
                .cardCount()
            }
        } else if total > 0, let reading = detail?.reading {
            HStack(spacing: dimensions.spacing.space8) {
                let start = max(reading.number - 1, 0)
                Progress(from: start / count, to: (start + reading.progress) / count)

                Text(
                    "\(Text("Ch. \(ReadingFormat.number(reading.number))").foregroundStyle(.primary)) \(Text(verbatim: "·").foregroundStyle(.tertiary)) \(reading.progress.formatted(.percent.precision(.fractionLength(0))))"
                )
                .cardCount()
            }
        } else if total > 0, let lastRead = detail?.lastRead {
            HStack(spacing: dimensions.spacing.space8) {
                Progress(from: Double(detail?.readChapters ?? 0) / count, to: nil)

                Text(
                    "\(Text("Ch. \(ReadingFormat.number(lastRead))").foregroundStyle(.primary)) of \(total)"
                )
                .cardCount()
            }
        }
    }

    private func Progress(from start: Double, to end: Double?) -> some View {
        let start = min(start, 1)

        return Canvas { context, size in
            let sessionX = size.width * start
            let readWidth = end == nil ? sessionX : max(sessionX - Layout.barGap, 0)
            let track = CGRect(origin: .zero, size: size)
            let readRect = CGRect(x: 0, y: 0, width: readWidth, height: size.height)

            context.fill(Capsule().path(in: track), with: .style(.quaternary))
            if readWidth > 0 {
                context.fill(Capsule().path(in: readRect), with: .style(.primary))
            }
            if let end {
                let sessionRect = CGRect(
                    x: sessionX, y: 0, width: max(size.width * min(end, 1) - sessionX, size.height),
                    height: size.height)
                context.fill(Capsule().path(in: sessionRect), with: .color(Palette.Tone.brand.text))
            }
        }
        .frame(height: Layout.barHeight)
        .accessibilityHidden(true)
    }
}
