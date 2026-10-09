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
    var authors: String? = nil
    var sources: [String] = []
    var totalChapters: Int = 0
    var readChapters: Int = 0
    var next: Double? = nil
    var obscured: Bool = false
    var zoom: ZoomSource?

    @Environment(\.dimensions) private var dimensions

    private enum Layout {
        static let barHeight: CGFloat = 4
        static let barGap: CGFloat = 2
    }

    var body: some View {
        SeriesCard(
            title: title, cover: cover, authors: authors, sources: sources, obscured: obscured,
            zoom: zoom
        ) {
            Footer
        }
    }

    private var Footer: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
            HStack(spacing: dimensions.spacing.space4) {
                Text("\(count) NEW")
                    .font(.caption2)
                    .fontWeight(.bold)
                    .foregroundStyle(Palette.Tone.brand.text)
                    .padding(.horizontal, dimensions.spacing.space8)
                    .padding(.vertical, dimensions.spacing.space2)
                    .background(Palette.Tone.brand.subtle, in: .capsule)

                Spacer(minLength: dimensions.spacing.space4)

                LiveRelative(date: latest) { Text("\(Image(systemName: "clock")) \($0)") }
                    .font(.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(.secondary)
            }

            if totalChapters > 0 {
                HStack(spacing: dimensions.spacing.space8) {
                    Progress

                    Group {
                        if let next {
                            Text("Ch. \(ReadingFormat.number(next)) of \(totalChapters)")
                        } else {
                            Text("^[\(totalChapters) chapter](inflect: true)")
                        }
                    }
                    .font(.caption2)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                }
            }
        }
    }

    struct Actions: View {
        let target: ContinueTarget
        let onRead: () -> Void
        let onMarkRead: () -> Void

        var body: some View {
            let number = ReadingFormat.number(target.number)
            let resuming = if case .resume = target { true } else { false }

            Button(
                resuming ? "Continue Chapter \(number)" : "Read Chapter \(number)",
                systemImage: "book", action: onRead)
            Button("Mark New Chapters as Read", systemImage: "checkmark.circle", action: onMarkRead)
        }
    }

    private var Progress: some View {
        let total = Double(totalChapters)
        let read = min(Double(readChapters) / total, 1)
        let new = min(Double(count) / total, 1)

        return Canvas { context, size in
            let newX = size.width * (1 - new)
            let readWidth = min(size.width * read, max(newX - Layout.barGap, 0))
            let track = CGRect(origin: .zero, size: size)
            let readRect = CGRect(x: 0, y: 0, width: readWidth, height: size.height)
            let newRect = CGRect(x: newX, y: 0, width: size.width - newX, height: size.height)

            context.fill(Capsule().path(in: track), with: .style(.quaternary))
            context.fill(Capsule().path(in: readRect), with: .style(.primary))
            context.fill(Capsule().path(in: newRect), with: .color(Palette.Tone.brand.text))
        }
        .frame(height: Layout.barHeight)
        .accessibilityHidden(true)
    }
}
