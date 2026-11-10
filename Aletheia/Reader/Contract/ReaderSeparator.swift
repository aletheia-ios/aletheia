//
//  ReaderSeparator.swift
//  Aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import Foundation
import SwiftUI
import UIKit

struct ReaderSeparatorModel: Equatable, Sendable {
    let boundary: ReaderBoundary
    var direction: ReadingDirection

    var terminal: Terminal?
    var continuity: Continuity?
    var gap: Gap?
    var destination: Destination

    var event: EventStatus?

    var crossed: Bool = false

    var completable: Bool = false

    var trackers: [Tracker] = []

    struct Terminal: Equatable, Sendable {
        let number: Double
        let title: String
    }

    struct Tracker: Equatable, Sendable, Identifiable {
        let id: String
        let name: String
        var icon: String?
        var state: State

        enum State: Equatable, Sendable {
            case queued
            case loading
            case tracked
            case skipped
            case paused
            case errored(String)
            case signedOut
        }
    }

    enum EventStatus: Equatable, Sendable {
        case recording
        case recorded
    }

    struct Continuity: Equatable, Sendable {
        var source: String?
        var scanlator: String?
        var language: String?

        var isEmpty: Bool {
            source == nil && scanlator == nil && language == nil
        }
    }

    struct Gap: Equatable, Sendable, Identifiable {
        var id: String { "\(from)-\(to)" }

        let from: Double
        let to: Double
        let count: Int
        var sources: [String] = []
    }

    enum Destination: Equatable, Sendable {
        case chapter(number: Double, title: String)
        case loading(number: Double?)
        case failed(ReaderError)
        case caughtUp
        case startOfSeries
    }

    var action: Action? {
        switch destination {
        case .failed(let error): error.isRetryable ? .retry : nil
        case .caughtUp: completable ? .complete : nil
        default: nil
        }
    }

    enum Action: Equatable, Sendable {
        case retry
        case complete
    }
}

// MARK: - Measurement

extension ReaderSeparatorModel {
    enum Metrics {
        static let padding: CGFloat = 12
        static let spacing: CGFloat = 16
        static let group: CGFloat = 6
        static let terminal: CGFloat = 52
        static let continuity: CGFloat = 20
        static let trackerRow: CGFloat = 22
        static let trackerGap: CGFloat = 4
        static let rule: CGFloat = 24
        static let destination: CGFloat = 64
        static let action: CGFloat = 44

        static func scaled(_ value: CGFloat, _ category: UIContentSizeCategory) -> CGFloat {
            UIFontMetrics.default.scaledValue(
                for: value,
                compatibleWith: UITraitCollection(preferredContentSizeCategory: category)
            )
        }
    }

    var height: CGFloat { height(for: .large) }

    func height(for category: UIContentSizeCategory) -> CGFloat {
        var slots: [CGFloat] = []

        if terminal != nil {
            slots.append(behind(for: category))
            slots.append(Metrics.rule)
        }

        slots.append(ahead(for: category))
        slots.append(Metrics.scaled(Metrics.action, category))

        let content = slots.reduce(0, +)
        let gaps = Metrics.spacing * CGFloat(max(0, slots.count - 1))
        return Metrics.padding * 2 + content + gaps
    }

    func behind(for category: UIContentSizeCategory) -> CGFloat {
        let terminalHeight = Metrics.scaled(Metrics.terminal, category)
        guard !trackers.isEmpty else { return terminalHeight }

        let row = Metrics.scaled(Metrics.trackerRow, category)
        let rows = CGFloat(trackers.count) * row
        let gaps = Metrics.trackerGap * CGFloat(trackers.count - 1)
        return terminalHeight + Metrics.group + rows + gaps
    }

    private func ahead(for category: UIContentSizeCategory) -> CGFloat {
        var height = Metrics.scaled(Metrics.destination, category)
        if continuity?.isEmpty == false {
            height += Metrics.group + Metrics.scaled(Metrics.continuity, category)
        }
        return height
    }
}

extension UIContentSizeCategory {
    init(_ size: DynamicTypeSize) {
        self =
            switch size {
            case .xSmall: .extraSmall
            case .small: .small
            case .medium: .medium
            case .large: .large
            case .xLarge: .extraLarge
            case .xxLarge: .extraExtraLarge
            case .xxxLarge: .extraExtraExtraLarge
            case .accessibility1: .accessibilityMedium
            case .accessibility2: .accessibilityLarge
            case .accessibility3: .accessibilityExtraLarge
            case .accessibility4: .accessibilityExtraExtraLarge
            case .accessibility5: .accessibilityExtraExtraExtraLarge
            @unknown default: .large
            }
    }
}

// MARK: - Static facts

struct ReaderBoundaryInfo: Equatable, Sendable {
    var continuity: ReaderSeparatorModel.Continuity?
    var gap: ReaderSeparatorModel.Gap?

    static let none = ReaderBoundaryInfo()
}

extension ReaderSeparatorModel.Gap {
    static func between(_ previous: Double, _ next: Double) -> Self? {
        let low = previous.rounded(.down)
        let high = next.rounded(.down)
        let missing = Int(high - low) - 1
        guard missing >= 1 else { return nil }
        return .init(from: low + 1, to: high - 1, count: missing)
    }
}
