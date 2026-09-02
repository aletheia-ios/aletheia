//
//  BackupRestoreOrbit.swift
//  aletheia
//
//  Created by Angelo Carasig on 2/9/2026.
//

import SwiftUI

struct BackupRestoreOrbit: View {
    let done: Int
    let total: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var orbiting = false

    private enum Layout {
        static let diameter: CGFloat = 208
        static let ringWidth: CGFloat = 12
        static let dashInset: CGFloat = 16
        static let dashPattern: [CGFloat] = [1.5, 9]
        static let headSize: CGFloat = 12
        static let glowInset: CGFloat = 28
        static let glowBlur: CGFloat = 36
        static let glowBase: Double = 0.14
        static let glowGain: Double = 0.26
        static let breathScale: CGFloat = 1.08
        static let trackOpacity: Double = 0.12
        static let dashOpacity: Double = 0.3
        static let arcTailOpacity: Double = 0.3
        static let orbitDuration: Double = 22
        static let breathDuration: Double = 2.6
        static let percentSize: CGFloat = 48
    }

    private var fraction: Double {
        guard total > 0 else { return 0 }
        return min(max(Double(done) / Double(total), 0), 1)
    }

    var body: some View {
        ZStack {
            Glow
            Dashes
            Track
            Arc
            Head
            Readout
        }
        .frame(width: Layout.diameter, height: Layout.diameter)
        .animation(.smooth(duration: 0.5), value: fraction)
        .onAppear { orbiting = !reduceMotion }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Restoring library")
        .accessibilityValue(
            "\(done) of \(total) series, \(fraction.formatted(.percent.precision(.fractionLength(0))))"
        )
    }

    private var Glow: some View {
        Circle()
            .fill(.brand)
            .padding(Layout.glowInset)
            .blur(radius: Layout.glowBlur)
            .opacity(Layout.glowBase + Layout.glowGain * fraction)
            .scaleEffect(orbiting ? Layout.breathScale : 1)
            .animation(
                .easeInOut(duration: Layout.breathDuration).repeatForever(autoreverses: true),
                value: orbiting
            )
    }

    private var Dashes: some View {
        Circle()
            .inset(by: Layout.ringWidth + Layout.dashInset)
            .stroke(
                style: StrokeStyle(lineWidth: 1, lineCap: .round, dash: Layout.dashPattern)
            )
            .foregroundStyle(.brand.opacity(Layout.dashOpacity))
            .rotationEffect(.degrees(orbiting ? 360 : 0))
            .animation(
                .linear(duration: Layout.orbitDuration).repeatForever(autoreverses: false),
                value: orbiting
            )
    }

    private var Track: some View {
        Circle()
            .inset(by: Layout.ringWidth / 2)
            .stroke(lineWidth: Layout.ringWidth)
            .foregroundStyle(.brand.opacity(Layout.trackOpacity))
    }

    private var Arc: some View {
        Circle()
            .inset(by: Layout.ringWidth / 2)
            .trim(from: 0, to: fraction)
            .stroke(
                AngularGradient(
                    colors: [.brand.opacity(Layout.arcTailOpacity), .brand],
                    center: .center
                ),
                style: StrokeStyle(lineWidth: Layout.ringWidth, lineCap: .round)
            )
            .rotationEffect(.degrees(-90))
    }

    private var Head: some View {
        Circle()
            .fill(.brand)
            .frame(width: Layout.headSize, height: Layout.headSize)
            .offset(y: -(Layout.diameter - Layout.ringWidth) / 2)
            .rotationEffect(.degrees(360 * fraction))
            .opacity(fraction > 0 && fraction < 1 ? 1 : 0)
    }

    private var Readout: some View {
        VStack(spacing: Dimensions.Spacing.space4) {
            Text(fraction.formatted(.percent.precision(.fractionLength(0))))
                .font(.system(size: Layout.percentSize, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText(value: fraction))

            Text("\(done) of \(total) series")
                .font(.footnote)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .contentTransition(.numericText(value: Double(done)))
        }
    }
}

#if DEBUG
    #Preview("Orbit") {
        VStack(spacing: Dimensions.Spacing.space40) {
            BackupRestoreOrbit(done: 0, total: 187)
            BackupRestoreOrbit(done: 84, total: 187)
        }
    }
#endif
