//
//  CoverImage.swift
//  Aletheia
//
//  Created by Angelo Carasig on 11/8/2026.
//

import Kingfisher
import SwiftUI

struct CoverImage: View {
    let url: URL?
    var referer: URL? = nil
    var slug: String? = nil
    var sourceID: Int64? = nil
    var contentMode: SwiftUI.ContentMode = .fill
    var placeholderOpacity: Double = ShimmerStyle.fill
    let decode: Decode
    var onLoad: ((CGSize) -> Void)? = nil

    @Environment(\.dimensions) private var dimensions
    @Environment(\.compositor) private var compositor
    @Environment(\.displayScale) private var displayScale
    @State private var failed = false

    private enum Layout {
        static let glyphScale: CGFloat = 0.28
        static let glyphCeiling: CGFloat = 28
    }

    enum Decode: Equatable {
        case fit(CGSize)
        case fill(CGSize)
        case original

        var processor: any ImageProcessor {
            switch self {
            case .fit(let size): CoverDownsampler(size: size, mode: .fit)
            case .fill(let size): CoverDownsampler(size: size, mode: .fill)
            case .original: DefaultImageProcessor.default
            }
        }

        var isReady: Bool {
            switch self {
            case .fit(let size), .fill(let size): size.width > 0 && size.height > 0
            case .original: true
            }
        }
    }

    var body: some View {
        Group {
            if let url, !failed {
                if decode.isReady {
                    KFImage(url)
                        .requestModifier(
                            AnyModifier.cover(
                                slug: slug, sourceID: sourceID, registry: compositor.registry,
                                referer: referer)
                        )
                        .setProcessor(decode.processor)
                        .scaleFactor(displayScale)
                        .loadDiskFileSynchronously(false)
                        .backgroundDecode()
                        .onSuccess { onLoad?($0.image.size) }
                        .resizable()
                        .placeholder { Fill.shimmer() }
                        .onFailure { _ in failed = true }
                        .fade(duration: 0.25)
                        .aspectRatio(contentMode: contentMode)
                } else {
                    Fill.shimmer()
                }
            } else {
                Unavailable
            }
        }
        .onChange(of: url) { failed = false }
    }

    private var Fill: some View {
        Rectangle().fill(.primary.opacity(placeholderOpacity))
    }

    private var Unavailable: some View {
        Fill.overlay {
            GeometryReader { geometry in
                let side = min(geometry.size.width, geometry.size.height)

                Image(systemName: "photo")
                    .font(.system(size: min(side * Layout.glyphScale, Layout.glyphCeiling)))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}
