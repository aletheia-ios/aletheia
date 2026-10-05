//
//  DetailsHeader.swift
//  aletheia
//
//  Created by Angelo Carasig on 6/8/2026.
//

import Kingfisher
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
    @Environment(\.displayScale) private var displayScale

    private enum Layout {
        static let coverAspect: CGFloat = 11 / 16
        static let coverMaxWidth: CGFloat = 200
        static var coverMaxHeight: CGFloat { DetailsHeader.coverWidth / coverAspect }
        static let fadeDuration: Double = 0.25
        static let placeholderOpacity: Double = 0.1
        static var coverTarget: CGSize { CGSize(width: coverMaxWidth, height: coverMaxHeight) }
    }

    @State private var measured: CGSize = .zero
    @State private var unavailable = false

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
            Cover

            VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                Title
                Authors
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var Cover: some View {
        if unavailable {
            Unavailable
        } else {
            Artwork
        }
    }

    private var Unavailable: some View {
        Placeholder
            .overlay {
                Image(systemName: "photo")
                    .font(.title2)
                    .foregroundStyle(.tertiary)
            }
            .frame(width: coverFrame.width, height: coverFrame.height)
            .clipShape(.rect(cornerRadius: dimensions.radius.radius16, style: .continuous))
            .frame(maxWidth: .infinity, alignment: .leading)
            .tappable(action: onOpenCovers)
    }

    private var Artwork: some View {
        KFImage(cover)
            .requestModifier(AnyModifier.cover(source, referer: referer))
            .setProcessor(DownsamplingImageProcessor(size: Layout.coverTarget))
            .scaleFactor(displayScale)
            .backgroundDecode()
            .onSuccess { measured = $0.image.size }
            .resizable()
            .placeholder { Placeholder }
            .onFailure { _ in unavailable = true }
            .fade(duration: Layout.fadeDuration)
            .scaledToFill()
            .id(cover)
            .transition(.opacity)
            .frame(width: coverFrame.width, height: coverFrame.height)
            .clipShape(.rect(cornerRadius: dimensions.radius.radius16, style: .continuous))
            .frame(maxWidth: .infinity, alignment: .leading)
            .animation(.settle, value: coverFrame)
            .animation(.settle, value: cover)
            .tappable(action: onOpenCovers)
            .onChange(of: cover) { unavailable = false }
    }

    private var Placeholder: some View {
        Rectangle()
            .fill(.primary.opacity(Layout.placeholderOpacity))
            .shimmer()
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
