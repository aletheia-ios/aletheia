//
//  InsightsRuler.swift
//  Aletheia
//
//  Created by Angelo Carasig on 9/10/2026.
//

import SwiftUI

struct InsightsRuler: View {
    let hours: [Int]
    let window: InsightsViewModel.Habit.Window
    let tone: InsightsPage.Tone
    let width: CGFloat
    let shown: Bool
    let delay: Double

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Layout {
        static let start = 12
        static let slots = 24
        static let height: CGFloat = 78
        static let inset: CGFloat = 20
        static let radius: CGFloat = 8
        static let tilt: Double = -2
        static let rise: CGFloat = 40
        static let markTop: CGFloat = 26
        static let markHeight: CGFloat = 26
        static let markRadius: CGFloat = 3
        static let markTilt: Double = 1.5
        static let markFloor: Double = 0.3
        static let markRange: Double = 0.6
        static let bleed: CGFloat = 1
        static let major: CGFloat = 18
        static let middle: CGFloat = 12
        static let minor: CGFloat = 7
        static let tickWidth: CGFloat = 1.2
        static let labelSize: CGFloat = 9
        static let labelBottom: CGFloat = 10
        static let labels = [0, 6, 12, 18, 24]
        static let noteGap: CGFloat = 8
        static let noteTint: Double = 0.45
        static let arrowInset: CGFloat = 6
        static let flip: CGFloat = 0.6
        static let swipe: Double = 0.35
        static let stroke: Double = 0.15
        static let stagger: Double = 0.03
    }

    var body: some View {
        let slot = max(width - Layout.inset * 2, 0) / CGFloat(Layout.slots)
        let spots = (0..<Layout.slots).filter {
            InsightsViewModel.window(for: hour(at: $0)) == window
        }
        let anchor = Layout.inset + slot * CGFloat((spots.first ?? 0) + (spots.last ?? 0) + 1) / 2
        let leading = anchor < width * Layout.flip

        VStack(alignment: .leading, spacing: Layout.noteGap) {
            ZStack(alignment: .topLeading) {
                Marks(slot: slot)
                Ticks(slot: slot)
                Labels(slot: slot)
            }
            .frame(width: slot * CGFloat(Layout.slots), height: Layout.height)
            .padding(.horizontal, Layout.inset)
            .background(InsightsPaper.paper, in: .rect(cornerRadius: Layout.radius))
            .rotationEffect(.degrees(shown ? Layout.tilt : 0))
            .offset(y: shown || reduceMotion ? 0 : Layout.rise)
            .opacity(shown ? 1 : 0)
            .shadow(color: .black.opacity(0.45), radius: 16, y: 10)
            .animation(.spring(duration: 0.6, bounce: 0.35).delay(delay), value: shown)

            Note(leading: leading)
                .padding(
                    leading ? .leading : .trailing,
                    (leading ? anchor : width - anchor) - Layout.arrowInset
                )
                .frame(maxWidth: .infinity, alignment: leading ? .leading : .trailing)
                .opacity(shown ? 1 : 0)
                .animation(
                    .easeOut(duration: 0.4).delay(
                        delay + Layout.swipe + Layout.stagger * Double(Layout.slots)),
                    value: shown)
        }
        .accessibilityHidden(true)
    }

    private func Marks(slot: CGFloat) -> some View {
        let peak = Double(max(hours.max() ?? 0, 1))

        return ForEach(0..<Layout.slots, id: \.self) { position in
            let value = Double(hours[hour(at: position)]) / peak
            if value > 0 {
                RoundedRectangle(cornerRadius: Layout.markRadius)
                    .fill(tone.background.opacity(Layout.markFloor + Layout.markRange * value))
                    .frame(width: slot + Layout.bleed * 2, height: Layout.markHeight)
                    .scaleEffect(x: shown || reduceMotion ? 1 : 0, anchor: .leading)
                    .animation(
                        .easeOut(duration: Layout.stroke)
                            .delay(delay + Layout.swipe + Layout.stagger * Double(position)),
                        value: shown
                    )
                    .rotationEffect(
                        .degrees(position.isMultiple(of: 2) ? Layout.markTilt : -Layout.markTilt)
                    )
                    .offset(x: CGFloat(position) * slot - Layout.bleed, y: Layout.markTop)
                    .blendMode(.multiply)
            }
        }
    }

    private func Ticks(slot: CGFloat) -> some View {
        Path { path in
            for position in 0...Layout.slots {
                let x = CGFloat(position) * slot
                let length =
                    position.isMultiple(of: 6)
                    ? Layout.major : position.isMultiple(of: 3) ? Layout.middle : Layout.minor
                path.move(to: CGPoint(x: x, y: 0))
                path.addLine(to: CGPoint(x: x, y: length))
            }
        }
        .stroke(InsightsPaper.printed, lineWidth: Layout.tickWidth)
    }

    private func Labels(slot: CGFloat) -> some View {
        ForEach(Layout.labels, id: \.self) { position in
            Text(label(hour(at: position)))
                .font(.system(size: Layout.labelSize, weight: .bold, design: .monospaced))
                .foregroundStyle(InsightsPaper.printed)
                .fixedSize()
                .position(x: CGFloat(position) * slot, y: Layout.height - Layout.labelBottom)
        }
    }

    private func Note(leading: Bool) -> some View {
        HStack(spacing: 6) {
            if leading {
                Image(systemName: "arrow.turn.left.up")
            }
            note
            if !leading {
                Image(systemName: "arrow.turn.right.up")
            }
        }
        .font(.callout)
        .fontWeight(.semibold)
        .italic()
        .foregroundStyle(tone.background.mix(with: .white, by: Layout.noteTint))
    }

    private var note: Text {
        switch window {
        case .morning: Text("mostly in the morning")
        case .afternoon: Text("mostly in the afternoon")
        case .evening: Text("mostly in the evening")
        case .night: Text("mostly after dark")
        }
    }

    private func hour(at position: Int) -> Int {
        (Layout.start + position) % Layout.slots
    }

    private func label(_ hour: Int) -> String {
        let date =
            Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: .now) ?? .now
        return date.formatted(.dateTime.hour())
    }
}
