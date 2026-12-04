//
//  InsightsCover.swift
//  Aletheia
//
//  Created by Angelo Carasig on 9/10/2026.
//

import SwiftUI

struct InsightsCover: View {
    let url: URL?
    let referer: URL?
    let slug: String?
    let shown: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Layout {
        static let width: CGFloat = 170
        static let height: CGFloat = 244
        static let radius: CGFloat = 14
        static let tilt: Double = -6
        static let flip: Double = -100
        static let drop: CGFloat = 90
        static let sway: Double = 7
        static let perspective: CGFloat = 0.5
        static let glarePeriod: TimeInterval = 4.5
        static let glareSweep = 0.35
        static let glareWidth: CGFloat = 0.4
        static let glareOpacity: Double = 0.45
        static let glareAngle: Double = 20
        static let coverSample = CGSize(width: width, height: height)
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: nil, paused: reduceMotion || !shown)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            let swaying = !reduceMotion && shown

            CoverImage(url: url, referer: referer, slug: slug, decode: .fill(Layout.coverSample))
                .frame(width: Layout.width, height: Layout.height)
                .overlay { Glare(time) }
                .clipShape(.rect(cornerRadius: Layout.radius))
                .rotation3DEffect(
                    .degrees(swaying ? sin(time * 0.8) * Layout.sway : 0),
                    axis: (x: 0, y: 1, z: 0), perspective: Layout.perspective)
                .rotation3DEffect(
                    .degrees(swaying ? cos(time * 0.6) * Layout.sway / 2 : 0),
                    axis: (x: 1, y: 0, z: 0), perspective: Layout.perspective)
        }
        .rotation3DEffect(
            .degrees(shown || reduceMotion ? 0 : Layout.flip),
            axis: (x: 0, y: 1, z: 0), perspective: Layout.perspective)
        .rotationEffect(.degrees(shown ? Layout.tilt : Layout.tilt * 3))
        .offset(y: shown || reduceMotion ? 0 : Layout.drop)
        .opacity(shown ? 1 : 0)
        .shadow(color: .black.opacity(0.4), radius: 24, y: 14)
        .animation(.spring(duration: 0.9, bounce: 0.35), value: shown)
        .accessibilityHidden(true)
    }

    private func Glare(_ time: Double) -> some View {
        let phase = time.truncatingRemainder(dividingBy: Layout.glarePeriod) / Layout.glarePeriod
        let sweep = min(phase / Layout.glareSweep, 1)

        return GeometryReader { geo in
            let band = geo.size.width * Layout.glareWidth
            LinearGradient(
                colors: [.clear, .white.opacity(Layout.glareOpacity), .clear],
                startPoint: .leading, endPoint: .trailing
            )
            .frame(width: band, height: geo.size.height * 1.6)
            .rotationEffect(.degrees(Layout.glareAngle))
            .offset(x: -band * 1.5 + sweep * (geo.size.width + band * 3), y: -geo.size.height * 0.3)
        }
        .blendMode(.plusLighter)
        .opacity(shown && !reduceMotion ? 1 : 0)
    }
}
