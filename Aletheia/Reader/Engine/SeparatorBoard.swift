//
//  SeparatorBoard.swift
//  Aletheia
//
//  Created by Angelo Carasig on 1/12/2026.
//

import Foundation

@MainActor
protocol SeparatorStatus: AnyObject {
    func setEvent(_ status: ReaderSeparatorModel.EventStatus?, for chapter: ReaderChapter.ID)
    func setTrackers(_ value: [ReaderSeparatorModel.Tracker])
    func setTrackerState(
        _ state: ReaderSeparatorModel.Tracker.State, for chapter: ReaderChapter.ID, service: String)
}

struct SeparatorBoard {
    private let order: ChapterOrder
    private let boundaries: [ReaderChapter.ID: ReaderBoundaryInfo]

    private var completed: Set<ReaderChapter.ID> = []
    private var events: [ReaderChapter.ID: ReaderSeparatorModel.EventStatus] = [:]
    private var completable = false
    private var trackers: [ReaderSeparatorModel.Tracker] = []
    private var trackerStates: [ReaderChapter.ID: [String: ReaderSeparatorModel.Tracker.State]] =
        [:]

    init(order: ChapterOrder, boundaries: [ReaderChapter.ID: ReaderBoundaryInfo]) {
        self.order = order
        self.boundaries = boundaries
    }

    func separator(
        for boundary: ReaderBoundary,
        direction: ReadingDirection,
        residency: ChapterResidency
    ) -> ReaderSeparatorModel {
        switch boundary {
        case .start:
            return ReaderSeparatorModel(
                boundary: boundary,
                direction: direction,
                destination: .startOfSeries
            )

        case .after(let id):
            let info = boundaries[id] ?? .none
            let terminal = order.chapter(id).map {
                ReaderSeparatorModel.Terminal(number: $0.number, title: $0.title)
            }

            let model = ReaderSeparatorModel(
                boundary: boundary,
                direction: direction,
                terminal: terminal,
                continuity: info.continuity,
                gap: info.gap,
                destination: destination(after: id, residency: residency),
                event: events[id],
                crossed: completed.contains(id),
                completable: completable,
                trackers: trackerRows(for: id)
            )

            #if DEBUG
                return DemoSeparator.staged(model)
            #else
                return model
            #endif
        }
    }

    func destination(
        after id: ReaderChapter.ID,
        residency: ChapterResidency
    ) -> ReaderSeparatorModel.Destination {
        guard let next = order.neighbour(of: id, .forward) else { return .caughtUp }

        if let failure = residency.failure(of: next.id) { return .failed(failure) }
        if residency.contains(next.id) {
            return .chapter(number: next.number, title: next.title)
        }
        return .loading(number: next.number)
    }

    mutating func cross(_ chapter: ReaderChapter.ID) -> Bool {
        completed.insert(chapter).inserted
    }

    mutating func setCompletable(_ value: Bool) -> Bool {
        guard completable != value else { return false }
        completable = value
        return true
    }

    mutating func setEvent(
        _ status: ReaderSeparatorModel.EventStatus?, for chapter: ReaderChapter.ID
    ) -> Bool {
        guard events[chapter] != status else { return false }
        events[chapter] = status
        return true
    }

    mutating func setTrackers(_ value: [ReaderSeparatorModel.Tracker]) -> Bool {
        guard trackers != value else { return false }
        trackers = value
        return true
    }

    mutating func setTrackerState(
        _ state: ReaderSeparatorModel.Tracker.State,
        for chapter: ReaderChapter.ID,
        service: String
    ) -> Bool {
        guard trackerStates[chapter]?[service] != state else { return false }
        trackerStates[chapter, default: [:]][service] = state
        return true
    }

    private func trackerRows(for chapter: ReaderChapter.ID) -> [ReaderSeparatorModel.Tracker] {
        guard !trackers.isEmpty else { return [] }

        let states = trackerStates[chapter] ?? [:]
        return trackers.map { row in
            var resolved = row
            resolved.state = states[row.id] ?? .queued
            return resolved
        }
    }
}
