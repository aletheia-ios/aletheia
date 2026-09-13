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
    let open: (SeriesEntry) -> Void
    var zoom: ZoomSource?

    var body: some View {
        if session.alive {
            Row
                .contentShape(.rect)
                .tappable { open(.library(SeriesRecord.ID(rawValue: session.seriesId))) }
        } else {
            Row
        }
    }

    private var Row: some View {
        LibrarySeriesRow(
            title: session.seriesTitle,
            detail: Text(summary),
            cover: session.cover,
            path: session.path,
            zoom: zoom,
            style: .card,
            titleLines: 1,
            dimmed: !session.alive
        ) {
            Text(session.startedDate.formatted(date: .omitted, time: .shortened))
                .font(.caption)
                .foregroundStyle(.secondary)
                .layoutPriority(1)
        }
    }

    private var summary: String {
        var parts: [String] = []
        if session.chaptersRead > 0 {
            parts.append("\(session.chaptersRead) finished")
        }
        if session.pagesRead > 0 {
            parts.append("\(session.pagesRead) pages")
        }
        parts.append(ReadingFormat.duration(session.seconds))
        return parts.joined(separator: " · ")
    }
}
