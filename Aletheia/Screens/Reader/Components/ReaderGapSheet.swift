//
//  ReaderGapSheet.swift
//  Aletheia
//
//  Created by Angelo Carasig on 10/8/2026.
//

import SwiftUI

struct ReaderGapSheet: View {
    let gap: ReaderSeparatorModel.Gap

    @Environment(\.dimensions) private var dimensions
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            UnavailableView(gap.title, systemImage: "arrow.trianglehead.branch") {
                VStack(spacing: dimensions.spacing.space12) {
                    Text(
                        gap.count == 1
                            ? "No source you have installed has this chapter. Nothing has been removed from your library."
                            : "No source you have installed has these chapters. Nothing has been removed from your library."
                    )

                    if !gap.sources.isEmpty {
                        Text("Checked \(gap.sources.formatted(.list(type: .and)))")
                            .font(.caption)
                            .foregroundStyle(.muted)
                    }
                }
            }
            .toolbarTitleDisplayMode(.inline)
            .containerBackground(.clear, for: .navigation)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                        .labelStyle(.iconOnly)
                }
            }
        }
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
        .environment(\.colorScheme, .dark)
    }
}

extension ReaderSeparatorModel.Gap {
    var title: String {
        count == 1
            ? "Chapter \(ReadingFormat.number(from)) Unavailable"
            : "Chapters \(ReadingFormat.number(from))-\(ReadingFormat.number(to)) Unavailable"
    }

    var summary: String {
        count == 1
            ? "\(ReadingFormat.number(from)) unavailable"
            : "\(ReadingFormat.number(from))-\(ReadingFormat.number(to)) unavailable"
    }

    var spoken: String {
        count == 1
            ? "Chapter \(ReadingFormat.number(from)) unavailable"
            : "Chapters \(ReadingFormat.number(from)) to \(ReadingFormat.number(to)) unavailable"
    }
}
