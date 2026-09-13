//
//  UpdateCard.swift
//  aletheia
//
//  Created by Angelo Carasig on 10/8/2026.
//

import SwiftUI

struct UpdateCard: View {
    let title: String
    let cover: URL?
    let count: Int
    let latest: Date
    var obscured: Bool = false
    var zoom: ZoomSource?

    private enum Layout {
        static let titleLines = 2
    }

    var body: some View {
        LibrarySeriesRow(
            title: title,
            detail: Text("^[\(count) new chapter](inflect: true)")
                .fontWeight(.medium)
                .foregroundStyle(Palette.brandText),
            cover: cover,
            zoom: zoom,
            style: .card,
            titleLines: Layout.titleLines,
            obscured: obscured
        ) {
            LiveRelativeText(date: latest)
                .font(.caption2)
                .foregroundStyle(.muted)
        }
    }
}
