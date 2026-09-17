//
//  CoverImage.swift
//  aletheia
//
//  Created by Angelo Carasig on 11/8/2026.
//

import Kingfisher
import SwiftUI

struct CoverImage: View {
    let url: URL?
    var referer: URL? = nil
    var contentMode: SwiftUI.ContentMode = .fill
    var downsampleSize: CGSize? = nil

    @Environment(\.dimensions) private var dimensions
    @Environment(\.displayScale) private var displayScale
    @State private var failed = false

    private enum Layout {
        static let fillOpacity = 0.1
        static let glyphScale: CGFloat = 0.28
        static let glyphCeiling: CGFloat = 28
    }

    var body: some View {
        let processor: any ImageProcessor =
            if let downsampleSize {
                DownsamplingImageProcessor(size: downsampleSize)
            } else {
                DefaultImageProcessor.default
            }

        Group {
            if let url, !failed {
                KFImage(url)
                    .requestModifier(AnyModifier.referer(referer))
                    .setProcessor(processor)
                    .scaleFactor(displayScale)
                    .loadDiskFileSynchronously(false)
                    .backgroundDecode()
                    .resizable()
                    .placeholder { Fill.shimmer() }
                    .onFailure { _ in failed = true }
                    .fade(duration: 0.25)
                    .aspectRatio(contentMode: contentMode)
            } else {
                Unavailable
            }
        }
        .onChange(of: url) { failed = false }
    }

    private var Fill: some View {
        Rectangle().fill(.primary.opacity(Layout.fillOpacity))
    }

    private var Unavailable: some View {
        Fill.overlay {
            GeometryReader { geometry in
                let side = min(geometry.size.width, geometry.size.height)

                Image(systemName: "photo")
                    .font(.system(size: min(side * Layout.glyphScale, Layout.glyphCeiling)))
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}
