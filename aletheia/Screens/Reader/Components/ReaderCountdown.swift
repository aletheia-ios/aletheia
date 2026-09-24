//
//  ReaderCountdown.swift
//  aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import SwiftUI

struct ReaderCountdown: View {
    let engine: ReaderEngine

    private enum Layout {
        static let height: CGFloat = 3
        static let trackOpacity: Double = 0.2
    }

    var body: some View {
        let progress = engine.autoAdvanceProgress

        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(.white.opacity(Layout.trackOpacity))

                Capsule()
                    .fill(Palette.brand)
                    .frame(width: proxy.size.width * min(max(0, progress), 1))
            }
        }
        .frame(height: Layout.height)
        .frame(maxHeight: .infinity, alignment: .top)
        .allowsHitTesting(false)
    }
}
