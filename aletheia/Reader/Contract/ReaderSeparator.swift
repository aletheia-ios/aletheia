//
//  ReaderSeparator.swift
//  aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import Foundation

struct ReaderSeparatorModel: Equatable, Sendable {
    let boundary: ReaderBoundary
    var direction: ReadingDirection

    var terminal: Terminal?
    var continuity: Continuity?
    var gap: Gap?
    var destination: Destination

    var event: EventStatus?

    struct Terminal: Equatable, Sendable {
        let number: Double
        let title: String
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

    struct Gap: Equatable, Sendable {
        let from: Double
        let to: Double
        let count: Int
    }

    enum Destination: Equatable, Sendable {
        case chapter(number: Double, title: String)
        case loading(number: Double?)
        case failed(ReaderError)
        case caughtUp
        case startOfSeries
    }

    var action: Action? {
        guard case let .failed(error) = destination else { return nil }
        return error.isRetryable ? .retry : nil
    }

    enum Action: Equatable, Sendable {
        case retry
    }
}

// MARK: - Measurement

extension ReaderSeparatorModel {
    enum Metrics {
        static let padding: CGFloat = 12
        static let spacing: CGFloat = 16
        static let terminal: CGFloat = 52
        static let continuity: CGFloat = 28
        static let gap: CGFloat = 44
        static let rule: CGFloat = 24
        static let destination: CGFloat = 96
        static let action: CGFloat = 44
    }

    var height: CGFloat {
        var slots: [CGFloat] = []

        if terminal != nil {
            slots.append(Metrics.terminal)
            slots.append(Metrics.rule)
        }
        if continuity?.isEmpty == false { slots.append(Metrics.continuity) }
        if gap != nil { slots.append(Metrics.gap) }

        slots.append(Metrics.destination)
        slots.append(Metrics.action)

        let content = slots.reduce(0, +)
        let gaps = Metrics.spacing * CGFloat(max(0, slots.count - 1))
        return Metrics.padding * 2 + content + gaps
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
