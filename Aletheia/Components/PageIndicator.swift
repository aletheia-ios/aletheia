//
//  PageIndicator.swift
//  Aletheia
//
//  Created by Angelo Carasig on 18/10/2026.
//

import SwiftUI

struct PageIndicator: View {
    let count: Int
    let current: Int
    var visible: Int? = nil

    @Environment(\.dimensions) private var dimensions

    private enum Layout {
        static let pill: CGFloat = 8
        static let activePill: CGFloat = 20
        static let pillHeight: CGFloat = 4
        static let idlePill: Double = 0.45
        static let edgeScales: [CGFloat] = [0.5, 0.75]
    }

    var body: some View {
        let window = window

        HStack(spacing: dimensions.spacing.space4) {
            ForEach(window, id: \.self) { page in
                let active = page == current
                let scale = scale(page, in: window)
                Capsule()
                    .fill(.primary.opacity(active ? 1 : Layout.idlePill))
                    .frame(
                        width: active ? Layout.activePill : Layout.pill * scale,
                        height: Layout.pillHeight * scale
                    )
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .animation(.snappy, value: current)
        .accessibilityHidden(true)
    }

    private var window: Range<Int> {
        guard let visible, count > visible else { return 0..<count }
        let start = min(max(current - visible / 2, 0), count - visible)
        return start..<(start + visible)
    }

    private func scale(_ page: Int, in window: Range<Int>) -> CGFloat {
        let fromStart = page - window.lowerBound
        let fromEnd = window.upperBound - 1 - page
        if window.lowerBound > 0, fromStart < Layout.edgeScales.count {
            return Layout.edgeScales[fromStart]
        }
        if window.upperBound < count, fromEnd < Layout.edgeScales.count {
            return Layout.edgeScales[fromEnd]
        }
        return 1
    }
}
