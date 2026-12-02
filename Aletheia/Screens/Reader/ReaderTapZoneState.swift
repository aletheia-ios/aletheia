//
//  ReaderTapZoneState.swift
//  Aletheia
//
//  Created by Angelo Carasig on 1/12/2026.
//

import Observation
import SwiftUI

@MainActor
@Observable
final class ReaderTapZoneState {
    private let settings: ReaderSettings

    private(set) var layout: ReaderTapZones.Layout
    private(set) var isFlashing = false
    private var isFlipped: Bool

    @ObservationIgnored private var flashing: Task<Void, Never>?

    private enum Flash {
        static let duration: Duration = .seconds(3)
        static let settle: Animation = .easeOut(duration: 0.2)
    }

    init(settings: ReaderSettings) {
        self.settings = settings
        self.layout = settings.tapZone
        self.isFlipped = settings.tapZonesReversed
    }

    func reversed(for mode: Orientation?) -> Bool {
        ReaderTapZones.reversed(for: mode ?? .leftToRight, manual: isFlipped)
    }

    func set(_ layout: ReaderTapZones.Layout) -> Bool {
        guard layout != self.layout else { return false }
        self.layout = layout
        settings.tapZone = layout
        return true
    }

    func setReversed(_ value: Bool, rightToLeft: Bool) -> Bool {
        let manual = value != rightToLeft
        guard manual != isFlipped else { return false }
        isFlipped = manual
        settings.tapZonesReversed = manual
        return true
    }

    func flash() {
        guard layout != .off else { return }

        flashing?.cancel()
        flashing = Task { [weak self] in
            withAnimation(Flash.settle) { self?.isFlashing = true }
            try? await Task.sleep(for: Flash.duration)
            guard !Task.isCancelled else { return }
            withAnimation(Flash.settle) { self?.isFlashing = false }
        }
    }

    func cancel() {
        flashing?.cancel()
    }
}
