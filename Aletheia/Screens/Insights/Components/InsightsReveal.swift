//
//  InsightsReveal.swift
//  Aletheia
//
//  Created by Angelo Carasig on 9/10/2026.
//

import SwiftUI

struct InsightsReveal: TextRenderer, Animatable {
    var progress: Double
    var motion = true

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    private enum Layout {
        static let spread = 0.6
        static let rise: CGFloat = 16
        static let blur: CGFloat = 8
    }

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        let glyphs = layout.flatMap { line in line.flatMap { $0 } }
        let window = 1 - Layout.spread

        for (index, glyph) in glyphs.enumerated() {
            let start =
                glyphs.count > 1 ? Layout.spread * Double(index) / Double(glyphs.count - 1) : 0
            let local = min(max((progress - start) / window, 0), 1)

            var copy = context
            copy.opacity = local
            if motion {
                copy.translateBy(x: 0, y: Layout.rise * (1 - local))
                copy.addFilter(.blur(radius: Layout.blur * (1 - local)))
            }
            copy.draw(glyph)
        }
    }
}
