//
//  PanelCard.swift
//  Aletheia
//
//  Created by Angelo Carasig on 3/12/2026.
//

import SwiftUI

struct PanelCard: View {
    let bookmark: PanelBookmarkRecord
    let cover: URL?

    @Environment(\.dimensions) private var dimensions
    @State private var slot: CGSize = .zero

    private enum Layout {
        static let panelAspect: CGFloat = 11 / 16
        static let emptyFillOpacity = 0.05
    }

    var body: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
            Color.clear
                .aspectRatio(Layout.panelAspect, contentMode: .fit)
                .onGeometryChange(for: CGSize.self) { proxy in
                    CGSize(width: proxy.size.width.rounded(), height: proxy.size.height.rounded())
                } action: {
                    slot = $0
                }
                .overlay {
                    if let cover {
                        if slot.width > 0 {
                            CoverImage(url: cover, decode: .fill(slot))
                        } else {
                            Placeholder.shimmer()
                        }
                    } else {
                        Placeholder
                    }
                }
                .clipShape(.rect(cornerRadius: dimensions.radius.radius12))

            VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                Text(bookmark.seriesTitle)
                    .font(.caption)
                    .fontWeight(.medium)
                    .lineLimit(1)

                Text(noteOrChapter(bookmark))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var Placeholder: some View {
        Rectangle()
            .fill(.primary.opacity(Layout.emptyFillOpacity))
    }

    private nonisolated func noteOrChapter(_ bookmark: PanelBookmarkRecord) -> String {
        if let note = bookmark.note, !note.trimmingCharacters(in: .whitespaces).isEmpty {
            return note
        }
        return ReadingFormat.chapter(bookmark.chapterNumber)
    }
}
