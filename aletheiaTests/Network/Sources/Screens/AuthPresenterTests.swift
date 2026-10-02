//
//  AuthPresenterTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 3/10/2026.
//

import Foundation
import Testing
@testable import aletheia

@MainActor
@Suite("AuthPresenter")
struct AuthPresenterTests {

    @Test
    func unmountRetiresView() {
        let presenter = AuthPresenter()
        let before = presenter.generation

        presenter.unmount()

        #expect(presenter.generation == before + 1)
    }

    @Test
    func cancelWaitsForDismissal() {
        let presenter = AuthPresenter()
        presenter.show(maneuver: "", onDismiss: {})
        presenter.cleared()
        let before = presenter.generation

        presenter.hide()
        presenter.unmount()

        #expect(presenter.phase == .dismissing)
        #expect(presenter.generation == before)
    }

    @Test
    func dismissalRetiresView() {
        let presenter = AuthPresenter()
        presenter.show(maneuver: "", onDismiss: {})
        presenter.cleared()
        presenter.hide()
        presenter.unmount()
        let before = presenter.generation

        presenter.dismissed()

        #expect(presenter.phase == .covert)
        #expect(presenter.generation == before + 1)
    }
}
