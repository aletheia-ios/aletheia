//
//  DetailsBackdrop.swift
//  aletheia
//
//  Created by Angelo Carasig on 6/8/2026.
//

import SwiftUI
import Kingfisher

@MainActor
@Observable
final class DetailsScroll {
    var offset: CGFloat = 0
}

extension DetailsBackdrop {
    static let heroHeight: CGFloat = 200

    static let rampDistance: CGFloat = 200

    static let rampStep: CGFloat = 8
}

struct DetailsBackdrop: View {
    let cover: URL?
    let referer: URL?
    let scroll: DetailsScroll

    @Environment(\.colorScheme) private var colorScheme

    private enum Layout {
        static let height: CGFloat = 700
        static let scrimStart: CGFloat = 0.50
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
        DownsamplingImageProcessor(size: Layout.sample) |> BlurImageProcessor(blurRadius: Layout.radius)

    private var progress: Double {
        min(max(scroll.offset / Self.rampDistance, 0), 1)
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
                    .opacity(progress)

                Scrim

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
                KFImage(cover)
                    .requestModifier(AnyModifier.referer(referer))
                    .setProcessor(processor ?? DefaultImageProcessor.default)
                    .resizable()
                    .placeholder { Placeholder }
                    .fade(duration: Layout.fadeDuration)
                    .scaledToFill()
                    .id(cover)
                    .transition(.opacity)
            }
            .clipped()
            .animation(.smooth(duration: 0.35), value: cover)
    }

    private var Placeholder: some View {
        Rectangle()
            .fill(.primary.opacity(Layout.placeholderOpacity))
            .shimmer()
    }

    private var Scrim: some View {
        LinearGradient(
            colors: [.clear, Palette.canvas],
            startPoint: UnitPoint(x: 0.5, y: Layout.scrimStart),
            endPoint: .bottom
        )
    }
}
