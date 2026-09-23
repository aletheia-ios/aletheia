//
//  AuthPresenter.swift
//  aletheia
//
//  Created by Angelo Carasig on 5/8/2026.
//

import Foundation
import SwiftUI
import UIKit
import WebKit

@MainActor
@Observable
final class AuthPresenter {
    enum Phase {
        case covert
        case clearing
        case raised
        case dismissing
    }

    private(set) var maneuver = ""
    private(set) var phase: Phase = .covert
    private(set) var generation = 0
    var onDismiss: (() -> Void)?

    @ObservationIgnored private var window: UIWindow?
    @ObservationIgnored private var previousKey: UIWindow?
    @ObservationIgnored private var pendingTeardown = false

    nonisolated init() {}

    @discardableResult
    func mount(_ page: WebPage) -> Bool {
        guard
            let scene = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene })
                .first(where: { $0.activationState == .foregroundActive })
        else { return false }

        teardown()
        phase = .covert
        generation += 1

        let window = UIWindow(windowScene: scene)
        window.windowLevel = .alert - 1
        window.backgroundColor = .clear
        window.isUserInteractionEnabled = false
        window.rootViewController = UIHostingController(
            rootView: AuthChallengeView(page: page, generation: generation, presenter: self))
        window.rootViewController?.view.backgroundColor = .clear
        window.isHidden = false
        self.window = window
        return true
    }

    func unmount() {
        guard phase == .covert else {
            pendingTeardown = true
            return
        }
        teardown()
    }

    private func teardown() {
        pendingTeardown = false
        window?.isHidden = true
        window = nil
    }

    func show(maneuver: String, onDismiss: @escaping () -> Void) {
        guard phase == .covert else { return }
        self.maneuver = maneuver
        self.onDismiss = onDismiss
        window?.isUserInteractionEnabled = true
        previousKey = window?.windowScene?.keyWindow
        window?.makeKey()
        phase = .clearing
    }

    func cleared() {
        guard phase == .clearing else { return }
        phase = .raised
    }

    func hide() {
        onDismiss = nil
        window?.isUserInteractionEnabled = false
        previousKey?.makeKey()
        previousKey = nil

        switch phase {
        case .raised: phase = .dismissing
        case .clearing: phase = .covert
        case .covert, .dismissing: break
        }
    }

    func dismissed() {
        guard phase == .dismissing else { return }
        phase = .covert
        guard pendingTeardown else { return }
        teardown()
    }
}

