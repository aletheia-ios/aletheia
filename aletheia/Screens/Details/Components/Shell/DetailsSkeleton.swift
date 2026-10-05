//
//  DetailsSkeleton.swift
//  aletheia
//
//  Created by Angelo Carasig on 6/8/2026.
//

import SwiftUI

struct DetailsSkeleton: View {
    @Environment(\.dimensions) private var dimensions

    private enum Layout {
        static let heroSpacer: CGFloat = DetailsBackdrop.heroHeight
        static let lastLineInset: CGFloat = 200
        static let backdropHeight: CGFloat = 480
        static let coverAspect: CGFloat = 11 / 16
        static let titleHeight: CGFloat = 24
        static let lineHeight: CGFloat = 12
        static let squareActions = 3
        static let chipHeight: CGFloat = 28
        static let rowHeight: CGFloat = 56
        static let synopsisLines = 4
        static let chips = 5
        static let rows = 4
        static let fillOpacity: Double = 0.1
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: dimensions.spacing.space20) {
                Spacer()
                    .frame(height: Layout.heroSpacer)

                Header
                Actions
                Synopsis
                Chips
                Rows
            }
            .padding(.horizontal, dimensions.spacing.space8)
            .padding(.bottom, dimensions.spacing.space48)
        }
        .shimmer()
        .background(alignment: .top) {
            LinearGradient(
                colors: [.primary.opacity(Layout.fillOpacity), .clear],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: Layout.backdropHeight)
            .ignoresSafeArea()
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var Header: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
            Block(cornerRadius: dimensions.radius.radius16)
                .aspectRatio(Layout.coverAspect, contentMode: .fit)
                .frame(width: DetailsHeader.coverWidth)

            VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                Block().frame(height: Layout.titleHeight)
                Block()
                    .frame(height: Layout.titleHeight)
                    .padding(.trailing, Layout.lastLineInset)
                Block().frame(width: DetailsHeader.coverWidth, height: Layout.lineHeight)
            }
        }
    }

    private var Actions: some View {
        HStack(spacing: dimensions.spacing.space8) {
            Block(cornerRadius: dimensions.radius.radius12)
            ForEach(0..<Layout.squareActions, id: \.self) { _ in
                Block(cornerRadius: dimensions.radius.radius12)
                    .frame(width: dimensions.size.controlL)
            }
        }
        .frame(height: dimensions.size.controlL)
    }

    private var Synopsis: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
            ForEach(0..<Layout.synopsisLines, id: \.self) { line in
                Block()
                    .frame(height: Layout.lineHeight)
                    .padding(.trailing, line == Layout.synopsisLines - 1 ? Layout.lastLineInset : 0)
            }
        }
    }

    private var Chips: some View {
        HStack(spacing: dimensions.spacing.space8) {
            ForEach(0..<Layout.chips, id: \.self) { _ in
                Block(cornerRadius: dimensions.radius.capsule)
                    .frame(height: Layout.chipHeight)
            }
        }
    }

    private var Rows: some View {
        VStack(spacing: dimensions.spacing.space12) {
            ForEach(0..<Layout.rows, id: \.self) { _ in
                Block(cornerRadius: dimensions.radius.radius12)
                    .frame(height: Layout.rowHeight)
            }
        }
    }

    private func Block(cornerRadius: CGFloat = 4) -> some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(.primary.opacity(Layout.fillOpacity))
    }
}
