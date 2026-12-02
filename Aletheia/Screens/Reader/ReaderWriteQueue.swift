//
//  ReaderWriteQueue.swift
//  Aletheia
//
//  Created by Angelo Carasig on 1/12/2026.
//

import Foundation
import UIKit

@MainActor
final class ReaderWriteQueue {
    private var work: Task<Void, Never>?
    private var committing: Task<Void, Never>?
    private var assertion: UIBackgroundTaskIdentifier = .invalid

    private enum Commit {
        static let assertion = "reader.commit"
    }

    func enqueue(_ operation: @escaping () async -> Void) {
        let previous = work

        work = Task { @MainActor in
            await previous?.value
            await operation()
        }
    }

    func drain() async {
        while let pending = work {
            await pending.value
            if work == pending { work = nil }
        }
    }

    func commit(_ finish: @escaping () async -> Void) async {
        let previous = committing
        let task = Task { @MainActor [self] in
            await previous?.value

            beginAssertion()
            defer { endAssertion() }

            await drain()
            await finish()
        }
        committing = task
        await task.value
    }

    func committed() async {
        await committing?.value
    }

    private func beginAssertion() {
        guard assertion == .invalid else { return }

        assertion = UIApplication.shared.beginBackgroundTask(withName: Commit.assertion) {
            [weak self] in
            Task { @MainActor in self?.endAssertion() }
        }
    }

    private func endAssertion() {
        guard assertion != .invalid else { return }

        UIApplication.shared.endBackgroundTask(assertion)
        assertion = .invalid
    }
}
