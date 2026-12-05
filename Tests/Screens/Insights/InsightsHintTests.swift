//
//  InsightsHintTests.swift
//  Tests
//
//  Created by Angelo Carasig on 3/12/2026.
//

import QuartzCore
import SwiftUI
import Testing
import UIKit

@testable import Aletheia

@MainActor
@Suite("Insights hint")
struct InsightsHintTests {

    private func hint() -> InsightsHintView {
        InsightsHintView(text: Text("Tap to begin"))
    }

    private func host(_ view: UIView) -> UIWindow {
        let window = UIWindow()
        window.frame = CGRect(x: 0, y: 0, width: 400, height: 800)
        view.frame = CGRect(x: 0, y: 0, width: 200, height: 40)
        window.addSubview(view)
        return window
    }

    private func keys(_ view: InsightsHintView) -> Set<String> {
        Set(view.host.view.layer.animationKeys() ?? [])
    }

    private func controlPoints(_ timing: CAMediaTimingFunction?) -> [Float] {
        (0..<4).flatMap { index -> [Float] in
            var point: [Float] = [0, 0]
            timing?.getControlPoint(at: index, values: &point)
            return point
        }
    }

    @Test func breathMatchesThePhaseAnimator() throws {
        let breathe = InsightsHintMotion.animation()
        #expect(breathe.keyPath == "opacity")
        #expect(breathe.fromValue as? Float == 1)
        #expect(breathe.toValue as? Float == 0.5)
        #expect(breathe.duration == 1.2)
        #expect(breathe.autoreverses)
        #expect(breathe.repeatCount == .infinity)
        #expect(
            controlPoints(breathe.timingFunction)
                == controlPoints(CAMediaTimingFunction(name: .easeInEaseOut)))
    }

    @Test func breathesInWindowWhenRunning() {
        let view = hint()
        let window = host(view)
        view.setRunning(true)
        #expect(keys(view) == ["breath"])
        withExtendedLifetime(window) {}
    }

    @Test func noBreathOutsideWindow() {
        let view = hint()
        view.setRunning(true)
        #expect(keys(view).isEmpty)
    }

    @Test func pausesWhenLeavingWindow() {
        let view = hint()
        let window = host(view)
        view.setRunning(true)
        view.removeFromSuperview()
        #expect(keys(view).isEmpty)
        window.addSubview(view)
        #expect(keys(view) == ["breath"])
    }

    @Test func noBreathWithReduceMotionOrOffScreen() {
        let view = hint()
        let window = host(view)
        view.setRunning(false)
        #expect(keys(view).isEmpty)
        #expect(view.host.view.layer.opacity == 1)
        withExtendedLifetime(window) {}
    }

    @Test func stopsBreathingAndRestsWhenRunningTurnsOff() {
        let view = hint()
        let window = host(view)
        view.setRunning(true)
        #expect(keys(view) == ["breath"])
        view.setRunning(false)
        #expect(keys(view).isEmpty)
        #expect(view.host.view.layer.opacity == 1)
        view.setRunning(true)
        #expect(keys(view) == ["breath"])
        withExtendedLifetime(window) {}
    }
}
