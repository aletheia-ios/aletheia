//
//  DetailsComposer+Cadence.swift
//  Aletheia
//
//  Created by Angelo Carasig on 15/8/2026.
//

import Observation
import SwiftUI

extension DetailsComposer {
    @MainActor
    @Observable
    final class Cadence: DetailsApplying {
        private(set) var state: State = .none
        private(set) var interval: Double?
        private(set) var dispersion: Double?

        @ObservationIgnored private var events: [Date] = []
        @ObservationIgnored private var claim: (value: Publication, attribution: String?)?

        private(set) var forced: State?
        private(set) var forcing = false

        @ObservationIgnored private let now: () -> Date
        @ObservationIgnored private let pause: Duration

        init(now: @escaping () -> Date = { .now }, pause: Duration = Limits.forcePause) {
            self.now = now
            self.pause = pause
        }

        enum State: Equatable {
            case none
            case finished(Publication, source: String?)
            case sparse(releases: Int)
            case overdue(by: Int)
            case irregular
            case dormant(since: Date)
            case predicted(Date, Confidence)
            case hiatus(source: String?)
        }

        enum Confidence: Equatable {
            case high
            case medium
        }

        var current: State { forced ?? state }

        var canForce: Bool {
            #if DEBUG
                if DemoMode.holds("details-estimating") { return true }
            #endif

            guard forced == nil, events.count >= Limits.forcedEvents else { return false }

            switch current {
            case .predicted, .overdue: return false
            default: return true
            }
        }

        var forceGlyph: String {
            switch current {
            case .irregular, .dormant: "arrow.clockwise"
            default: "wand.and.sparkles"
            }
        }

        func force() async {
            guard !forcing else { return }
            forcing = true
            defer { forcing = false }

            #if DEBUG
                try? await DemoMode.park("details-estimating")
            #endif

            try? await Task.sleep(for: pause)

            forced =
                Self.resolve(
                    events: events, claim: nil,
                    minimum: Limits.forcedEvents,
                    now: now()
                ).state
        }

        func apply(_ stored: Stored) {
            let next = Self.events(in: stored)
            guard next != events else { return }
            events = next
            claim = Self.publication(in: stored)
            forced = nil

            let resolved = Self.resolve(events: next, claim: claim, now: now())
            if state != resolved.state { state = resolved.state }
            if interval != resolved.interval { interval = resolved.interval }
            if dispersion != resolved.dispersion { dispersion = resolved.dispersion }
        }
    }
}

extension DetailsComposer.Cadence {
    enum Limits {
        static let batchHours: Double = 48
        static let window = 10
        static let minimumEvents = 4
        static let forcedEvents = 2
        static let forcePause: Duration = .milliseconds(500)
        static let breakFloor: Double = 21
        static let breakFactor: Double = 3
        static let dormantFloor: Double = 90
        static let dormantFactor: Double = 4
        static let tight: Double = 0.15
        static let loose: Double = 0.40
    }

    struct Resolved {
        let state: State
        let interval: Double?
        let dispersion: Double?
    }

    static func events(in stored: DetailsComposer.Stored) -> [Date] {
        var earliest: [Double: Date] = [:]
        for row in stored.chapters {
            guard row.publishedDate > Constants.Cadence.epoch else { continue }
            if let existing = earliest[row.number], existing <= row.publishedDate { continue }
            earliest[row.number] = row.publishedDate
        }

        var collapsed: [Date] = []
        for date in earliest.values.sorted() {
            guard let last = collapsed.last else {
                collapsed.append(date)
                continue
            }
            if date.timeIntervalSince(last) > Limits.batchHours * 3600 {
                collapsed.append(date)
            }
        }
        return collapsed
    }

    static func resolve(
        events: [Date],
        claim: (value: Publication, attribution: String?)?,
        minimum: Int = Limits.minimumEvents,
        now: Date = .now
    ) -> Resolved {
        let publication = claim

        if publication?.value == .Completed || publication?.value == .Cancelled {
            return Resolved(
                state: .finished(
                    publication?.value ?? .Completed,
                    source: publication?.attribution),
                interval: nil, dispersion: nil)
        }
        if publication?.value == .Hiatus {
            return Resolved(
                state: .hiatus(source: publication?.attribution),
                interval: nil, dispersion: nil)
        }
        guard events.count >= minimum, let last = events.last else {
            return Resolved(
                state: events.isEmpty ? .none : .sparse(releases: events.count),
                interval: nil, dispersion: nil)
        }

        let gaps = zip(events, events.dropFirst()).map { $1.timeIntervalSince($0) / 86400 }
        let recent = Array(gaps.suffix(Limits.window))
        let provisional = median(recent)
        let threshold = max(Limits.breakFloor, Limits.breakFactor * provisional)
        let inSeason = recent.filter { $0 <= threshold }
        let seasonal = inSeason.isEmpty ? recent : inSeason

        let gHat = median(seasonal)
        guard gHat > 0 else {
            return Resolved(state: .irregular, interval: nil, dispersion: nil)
        }
        let mad = seasonal.map { abs($0 - gHat) }.reduce(0, +) / Double(seasonal.count)
        let spread = mad / gHat

        let elapsed = now.timeIntervalSince(last) / 86400
        let dormant = max(Limits.dormantFloor, Limits.dormantFactor * gHat)

        if elapsed > dormant {
            return Resolved(state: .dormant(since: last), interval: gHat, dispersion: spread)
        }
        if spread >= Limits.loose {
            return Resolved(state: .irregular, interval: gHat, dispersion: spread)
        }
        if elapsed > gHat {
            return Resolved(
                state: .overdue(by: Int((elapsed - gHat).rounded())),
                interval: gHat, dispersion: spread)
        }

        let thin = seasonal.count < Limits.minimumEvents - 1
        let due = last.addingTimeInterval(gHat * 86400)
        return Resolved(
            state: .predicted(due, !thin && spread < Limits.tight ? .high : .medium),
            interval: gHat, dispersion: spread)
    }

    static func publication(in stored: DetailsComposer.Stored)
        -> (value: Publication, attribution: String?)?
    {
        let stating = stored.suppliers.filter { $0.publication != .Unknown && !$0.detached }
        guard let chosen = stating.first(where: \.isPublication) ?? stating.first else {
            return nil
        }
        return (chosen.publication, chosen.tracker?.name ?? chosen.sourceName)
    }

    static func median(_ values: [Double]) -> Double {
        guard !values.isEmpty else { return 0 }
        let sorted = values.sorted()
        let mid = sorted.count / 2
        return sorted.count.isMultiple(of: 2)
            ? (sorted[mid - 1] + sorted[mid]) / 2
            : sorted[mid]
    }
}

extension DetailsComposer.Cadence.State {
    struct Display: Equatable {
        let glyph: String
        let label: LocalizedStringKey
        let value: LocalizedStringKey?
    }

    var display: Display {
        switch self {
        case .none:
            return Display(
                glyph: "questionmark.circle",
                label: "No chapters to predict from", value: nil)

        case .finished(let publication, let source):
            let label: LocalizedStringKey
            switch (publication == .Cancelled, source) {
            case (true, let who?): label = "Series cancelled, per \(who)"
            case (true, nil): label = "Series cancelled"
            case (false, let who?): label = "Series completed, per \(who)"
            case (false, nil): label = "Series completed"
            }
            return Display(glyph: "checkmark.circle", label: label, value: nil)

        case .sparse(let releases):
            return Display(
                glyph: "questionmark.circle",
                label: releases <= 1
                    ? "All chapters arrived at once"
                    : "Not enough separate releases to predict yet",
                value: nil)

        case .irregular:
            return Display(
                glyph: "questionmark.circle",
                label: "Chapters arrive too irregularly to predict", value: nil)

        case .hiatus(let source):
            let label: LocalizedStringKey =
                source.map { "On hiatus, per \($0)" }
                ?? "On hiatus"
            return Display(glyph: "pause.circle", label: label, value: nil)

        case .dormant(let since):
            return Display(
                glyph: "moon.zzz",
                label: "No chapters since", value: Self.back(since))

        case .overdue(let days):
            return Display(
                glyph: "clock.badge.exclamationmark",
                label: "Next chapter overdue by",
                value: "^[\(days) day](inflect: true)")

        case .predicted(let date, let confidence):
            return Display(
                glyph: "clock",
                label: confidence == .high ? "Next chapter" : "Next chapter around",
                value: Self.forward(date))
        }
    }

    var detail: LocalizedStringKey? {
        switch self {
        case .none:
            nil
        case .finished:
            "No more chapters are expected"
        case .sparse(let releases):
            releases <= 1
                ? "With one release there's no gap between chapters to measure"
                : "A few more releases are needed to spot a pattern"
        case .irregular:
            "The gaps between chapters vary too much to predict"
        case .hiatus:
            "Releases are paused for now"
        case .dormant:
            "Much longer than this series usually goes without a chapter"
        case .overdue:
            "Later than the usual gap between chapters"
        case .predicted(_, .high):
            "Based on how steadily this series has been updating"
        case .predicted:
            "A rough guess, since releases have been uneven"
        }
    }

    private static func forward(_ date: Date) -> LocalizedStringKey {
        if Calendar.current.isDateInToday(date) { return "today" }
        if Calendar.current.isDateInTomorrow(date) { return "tomorrow" }
        let sameYear = Calendar.current.isDate(date, equalTo: .now, toGranularity: .year)
        let text = date.formatted(
            sameYear
                ? .dateTime.day().month(.abbreviated)
                : .dateTime.day().month(.abbreviated).year())
        return "\(text)"
    }

    private static func back(_ date: Date) -> LocalizedStringKey {
        let sameYear = Calendar.current.isDate(date, equalTo: .now, toGranularity: .year)
        let text = date.formatted(
            sameYear
                ? .dateTime.month(.wide)
                : .dateTime.month(.wide).year())
        return "\(text)"
    }
}
