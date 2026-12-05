//
//  Signposts.swift
//  Aletheia
//
//  Created by Angelo Carasig on 16/10/2026.
//

import MetricKit
import SwiftUI
import Synchronization
import os

enum Signposts {
    enum Interval: CaseIterable, Sendable {
        case openDatabase, seedSources, cleanUp, applySmartCollections, startServices
        case homeReady, libraryReady, detailsOpen, trackerSheetOpen, readerFirstPage
        case libraryScroll, readerScroll
        case searchReady, sourcesReady, activityReady, settingsOpen, panelBookmarksOpen
        case readHistoryOpen, insightsOpen

        var name: StaticString {
            switch self {
            case .openDatabase: "Open Database"
            case .seedSources: "Seed Sources"
            case .cleanUp: "Clean Up"
            case .applySmartCollections: "Apply Smart Collections"
            case .startServices: "Start Services"
            case .homeReady: "Home Ready"
            case .libraryReady: "Library Ready"
            case .detailsOpen: "Details Open"
            case .trackerSheetOpen: "Tracker Sheet Open"
            case .readerFirstPage: "Reader First Page"
            case .libraryScroll: "Library Scroll"
            case .readerScroll: "Reader Scroll"
            case .searchReady: "Search Ready"
            case .sourcesReady: "Sources Ready"
            case .activityReady: "Activity Ready"
            case .settingsOpen: "Settings Open"
            case .panelBookmarksOpen: "Saved Panels Open"
            case .readHistoryOpen: "Read History Open"
            case .insightsOpen: "Insights Open"
            }
        }

        var reported: Bool {
            switch self {
            case .homeReady, .libraryReady, .detailsOpen: true
            default: false
            }
        }
    }

    private static let signposter = OSSignposter(
        subsystem: Constants.App.identifier, category: .pointsOfInterest)

    private static let open = Mutex<[Interval: OSSignpostIntervalState]>([:])

    static func begin(_ interval: Interval) {
        let state = signposter.beginInterval(interval.name, id: signposter.makeSignpostID())
        open.withLock { $0[interval] = state }
        if interval.reported {
            mxSignpost(.begin, log: PerformanceReports.log, name: interval.name)
        }
    }

    static func end(_ interval: Interval) {
        guard let state = open.withLock({ $0.removeValue(forKey: interval) }) else { return }
        signposter.endInterval(interval.name, state)
        if interval.reported { mxSignpost(.end, log: PerformanceReports.log, name: interval.name) }
    }

    static func hitch(milliseconds: Int) {
        signposter.emitEvent("Hitch", "\(milliseconds)")
    }

    static func statement(_ sql: String, seconds: Double) {
        signposter.emitEvent(
            "SQL", "\(seconds * 1000, format: .fixed(precision: 3)) \(sql, privacy: .public)")
    }
}

extension AppTab {
    var readyInterval: Signposts.Interval? {
        switch self {
        case .home: nil
        case .library: .libraryReady
        case .search: .searchReady
        case .sources: .sourcesReady
        case .activity: .activityReady
        }
    }
}

extension View {
    func endsInterval(_ interval: Signposts.Interval, when ready: Bool) -> some View {
        modifier(IntervalEnd(interval: interval, ready: ready))
    }
}

private struct IntervalEnd: ViewModifier {
    let interval: Signposts.Interval
    let ready: Bool

    func body(content: Content) -> some View {
        content
            .onAppear { if ready { Signposts.end(interval) } }
            .onChange(of: ready) { _, ready in
                if ready { Signposts.end(interval) }
            }
    }
}
