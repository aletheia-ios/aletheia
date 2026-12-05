//
//  DetailsHeader.swift
//  Aletheia
//
//  Created by Angelo Carasig on 6/8/2026.
//

import SwiftUI
import UIKit

struct DetailsHeader: View {
    static let coverWidth: CGFloat = 160

    let cover: URL?
    let referer: URL?
    let source: Source?
    let title: String
    let authors: [String]
    var onOpenCovers: () -> Void
    var onOpenTitles: () -> Void
    var onSearchAll: () -> Void

    @Environment(\.dimensions) private var dimensions

    private enum Layout {
        static let coverAspect: CGFloat = 11 / 16
        static let coverMaxWidth: CGFloat = 200
        static var coverMaxHeight: CGFloat { DetailsHeader.coverWidth / coverAspect }
        static var coverTarget: CGSize { CGSize(width: coverMaxWidth, height: coverMaxHeight) }
    }

    @State private var measured: CGSize = .zero

    private var coverFrame: CGSize {
        guard measured.width > 0, measured.height > 0 else {
            return CGSize(width: Self.coverWidth, height: Layout.coverMaxHeight)
        }

        let scale = min(
            Layout.coverMaxWidth / measured.width,
            Layout.coverMaxHeight / measured.height
        )
        return CGSize(width: measured.width * scale, height: measured.height * scale)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
            Artwork

            VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                Title
                Authors
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var Artwork: some View {
        CoverImage(
            url: cover, referer: referer, slug: source?.descriptor.slug,
            decode: .fit(Layout.coverTarget), onLoad: { measured = $0 }
        )
        .id(cover)
        .transition(.opacity)
        .frame(width: coverFrame.width, height: coverFrame.height)
        .clipShape(.rect(cornerRadius: dimensions.radius.radius16, style: .continuous))
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(.settle, value: coverFrame)
        .animation(.settle, value: cover)
        .tappable(action: onOpenCovers)
    }

    private var Title: some View {
        Text(title)
            .font(.title2)
            .fontWeight(.semibold)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
            .contextMenu { TitleMenu }
            .tappable(action: onOpenTitles)
    }

    @ViewBuilder
    private var TitleMenu: some View {
        Button {
            UIPasteboard.general.string = title
        } label: {
            Label("Copy Title", systemImage: "doc.on.doc")
        }

        Button(action: onSearchAll) {
            Label("Search Every Source", systemImage: "magnifyingglass")
        }
    }

    @ViewBuilder
    private var Authors: some View {
        if !authors.isEmpty {
            Text(authors.joined(separator: ", "))
                .font(.subheadline)
                .foregroundStyle(.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

}
