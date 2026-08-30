//
//  GridWallpaper.swift
//  aletheia
//
//  Created by Angelo Carasig on 30/8/2026.
//

import SwiftUI

struct GridWallpaper: View {
    var spacing: CGFloat = 32
    var opacity: Double?

    @Environment(\.colorScheme) private var scheme
    @Environment(\.displayScale) private var displayScale

    private enum Layout {
        static let lightOpacity: Double = 0.06
        static let darkOpacity: Double = 0.08
    }

    private var ink: Double {
        opacity ?? (scheme == .dark ? Layout.darkOpacity : Layout.lightOpacity)
    }

    var body: some View {
        Canvas { context, size in
            var path = Path()

            var x = spacing
            while x < size.width {
                path.move(to: CGPoint(x: x, y: 0))
                path.addLine(to: CGPoint(x: x, y: size.height))
                x += spacing
            }

            var y = spacing
            while y < size.height {
                path.move(to: CGPoint(x: 0, y: y))
                path.addLine(to: CGPoint(x: size.width, y: y))
                y += spacing
            }

            context.stroke(
                path,
                with: .color(.primary.opacity(ink)),
                lineWidth: 1 / displayScale
            )
        }
        .allowsHitTesting(false)
    }
}

extension View {
    func wallpaper() -> some View {
        background {
            ZStack {
                Palette.canvas
                GridWallpaper()
            }
            .ignoresSafeArea()
        }
    }
}

private struct Sample: View {
    let spacing: CGFloat
    var opacity: Double?

    var body: some View {
        ZStack {
            Palette.canvas
            GridWallpaper(spacing: spacing, opacity: opacity)

            VStack(spacing: 16) {
                RoundedRectangle(cornerRadius: 12)
                    .fill(.primary.opacity(0.1))
                    .frame(width: 120, height: 175)

                Text("\(Int(spacing))pt")
                    .font(.caption)
                    .foregroundStyle(.muted)
            }
        }
        .ignoresSafeArea()
    }
}

#Preview("24pt") { Sample(spacing: 24) }
#Preview("32pt") { Sample(spacing: 32) }
#Preview("48pt") { Sample(spacing: 48) }
#Preview("Dark") { Sample(spacing: 32).preferredColorScheme(.dark) }
#Preview("Louder") { Sample(spacing: 32, opacity: 0.25) }
