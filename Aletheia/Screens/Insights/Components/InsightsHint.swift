//
//  InsightsHint.swift
//  Aletheia
//
//  Created by Angelo Carasig on 3/12/2026.
//

import SwiftUI
import UIKit

enum InsightsHintMotion {
    static let breath: TimeInterval = 1.2
    static let dim: Float = 0.5
    static let key = "breath"
    static let frameRate = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30)

    static func animation() -> CABasicAnimation {
        let breathe = CABasicAnimation(keyPath: "opacity")
        breathe.fromValue = 1
        breathe.toValue = dim
        breathe.duration = breath
        breathe.autoreverses = true
        breathe.repeatCount = .infinity
        breathe.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        breathe.isRemovedOnCompletion = false
        breathe.preferredFrameRateRange = frameRate
        return breathe
    }
}

struct InsightsHintLabel: View {
    let text: Text

    var body: some View {
        text
            .font(.subheadline)
            .fontWeight(.semibold)
            .foregroundStyle(.white.opacity(0.8))
    }
}

final class InsightsHintView: UIView {
    let host: UIHostingController<InsightsHintLabel>
    private var requested = false
    private var running = false

    init(text: Text) {
        host = UIHostingController(rootView: InsightsHintLabel(text: text))
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        host.view.backgroundColor = .clear
        addSubview(host.view)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        host.view.frame = bounds
    }

    func setText(_ text: Text) {
        host.rootView = InsightsHintLabel(text: text)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        apply()
    }

    func setRunning(_ running: Bool) {
        requested = running
        apply()
    }

    private func apply() {
        let next = requested && window != nil
        guard next != running else { return }
        running = next
        restart()
    }

    private func restart() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        host.view.layer.removeAllAnimations()
        host.view.layer.opacity = 1
        if running {
            host.view.layer.add(InsightsHintMotion.animation(), forKey: InsightsHintMotion.key)
        }
        CATransaction.commit()
    }
}

private struct InsightsHintLayer: UIViewRepresentable {
    let text: Text
    let running: Bool

    func makeUIView(context: Context) -> InsightsHintView {
        InsightsHintView(text: text)
    }

    func updateUIView(_ view: InsightsHintView, context: Context) {
        view.setText(text)
        view.setRunning(running)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: InsightsHintView, context: Context)
        -> CGSize?
    {
        uiView.host.sizeThatFits(
            in: CGSize(
                width: proposal.width ?? .greatestFiniteMagnitude,
                height: proposal.height ?? .greatestFiniteMagnitude))
    }
}

struct InsightsHint: View {
    let text: Text

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var onScreen = false

    var body: some View {
        InsightsHintLayer(text: text, running: !reduceMotion && onScreen)
            .onScreenChange { onScreen = $0 }
            .accessibilityRepresentation { InsightsHintLabel(text: text) }
    }
}
