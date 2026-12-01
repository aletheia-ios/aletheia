//
//  DetailsBackdrop.swift
//  Aletheia
//
//  Created by Angelo Carasig on 6/8/2026.
//

import Kingfisher
import SwiftUI

@MainActor
@Observable
final class DetailsScroll {
    var offset: CGFloat = 0
}

extension DetailsBackdrop {
    static let heroHeight: CGFloat = 200

    static let blurDistance: CGFloat = 200

    static let blurStep: CGFloat = 8
}

struct DetailsBackdrop: View {
    let cover: URL?
    let referer: URL?
    var source: Source? = nil
    let scroll: DetailsScroll
    var blurDistance: CGFloat = DetailsBackdrop.blurDistance
    var restingBlur: Double = 0

    var fadeStart: CGFloat = Layout.fadeStart
    var fadeEnd: CGFloat = Layout.fadeEnd

    @Environment(\.colorScheme) private var colorScheme
    @State private var failed = false

    fileprivate enum Layout {
        static let height: CGFloat = 700
        static let fadeStart: CGFloat = 0.50
        static let fadeEnd: CGFloat = 1
        static let fadeDuration: Double = 0.25
        static let placeholderOpacity: Double = 0.1
        static let sample = CGSize(width: 120, height: 180)
        static let radius: CGFloat = 12

        enum Dim {
            static let dark: ClosedRange<Double> = 0.20...0.65
            static let light: ClosedRange<Double> = 0.08...0.40
        }
    }

    private static let softened: any ImageProcessor =
        CoverDownsampler(size: Layout.sample)
        |> BlurImageProcessor(blurRadius: Layout.radius)

    private var progress: Double {
        min(max(scroll.offset / blurDistance, 0), 1)
    }

    private var dim: Double {
        let range = colorScheme == .dark ? Layout.Dim.dark : Layout.Dim.light
        return range.lowerBound + progress * (range.upperBound - range.lowerBound)
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Artwork(geometry.size)

                Artwork(geometry.size, processor: Self.softened)
                    .opacity(max(progress, restingBlur))

                Fade

                Palette.canvas
                    .opacity(dim)
            }
            .frame(width: geometry.size.width, height: Layout.height)
            .clipped()
            .ignoresSafeArea()
        }
    }

    private func Artwork(_ size: CGSize, processor: (any ImageProcessor)? = nil) -> some View {
        Color.clear
            .frame(width: size.width, height: Layout.height)
            .overlay {
                if cover != nil, !failed {
                    KFImage(cover)
                        .requestModifier(AnyModifier.cover(source, referer: referer))
                        .setProcessor(processor ?? DefaultImageProcessor.default)
                        .backgroundDecode()
                        .resizable()
                        .placeholder { Fill.shimmer() }
                        .onFailure { _ in failed = true }
                        .fade(duration: Layout.fadeDuration)
                        .scaledToFill()
                        .id(cover)
                        .transition(.opacity)
                } else {
                    Fill
                }
            }
            .clipped()
            .animation(.settle, value: cover)
            .onChange(of: cover) { failed = false }
    }

    private var Fill: some View {
        Rectangle()
            .fill(.primary.opacity(Layout.placeholderOpacity))
    }

    private var Fade: some View {
        LinearGradient(
            colors: [.clear, Palette.canvas],
            startPoint: UnitPoint(x: 0.5, y: fadeStart),
            endPoint: UnitPoint(x: 0.5, y: fadeEnd)
        )
    }
}
