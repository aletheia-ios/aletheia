//
//  BackupPhaseIcon.swift
//  Aletheia
//
//  Created by Angelo Carasig on 18/8/2026.
//

import SwiftUI

struct BackupPhaseIcon: View {
    let systemImage: String?
    let tint: Color
    var tintOpacity: Double = 0.15
    var isSpinning: Bool = false
    var bounceTrigger: Bool = false
    let namespace: Namespace.ID

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Layout {
        static let iconSize: CGFloat = 36
        static let glassSize: CGFloat = 96
    }

    var body: some View {
        Group {
            if isSpinning {
                Spinner(tint: tint)
                    .font(.system(size: Layout.iconSize))
                    .transition(reduceMotion ? .opacity : AnyTransition(.symbolEffect(.drawOn)))
            } else if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: Layout.iconSize))
                    .foregroundStyle(tint)
                    .symbolEffect(.bounce, value: bounceTrigger)
                    .contentTransition(reduceMotion ? .opacity : .symbolEffect(.replace))
                    .transition(reduceMotion ? .opacity : AnyTransition(.symbolEffect(.drawOn)))
            }
        }
        .frame(width: Layout.glassSize, height: Layout.glassSize)
        .glassEffect(.regular.tint(tint.opacity(tintOpacity)), in: .circle)
        .glassEffectID("icon", in: namespace)
    }
}
