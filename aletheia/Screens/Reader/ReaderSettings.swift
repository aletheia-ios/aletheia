//
//  ReaderSettings.swift
//  aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import Foundation

enum IncognitoMode: String, CaseIterable, Hashable, Identifiable, Sendable {
    case off
    case activityOnly
    case full

    var id: Self { self }

    var label: String {
        switch self {
        case .off: "Off"
        case .activityOnly: "Activity Only"
        case .full: "Full"
        }
    }

    var pickerLabel: String {
        self == .activityOnly ? "Activity" : label
    }

    var summary: String {
        switch self {
        case .off:
            "Activity, progress and trackers save as normal."
        case .activityOnly:
            "Hides Activity. Progress and trackers still update."
        case .full:
            "Hides Activity and pauses progress and tracker updates."
        }
    }

    var notice: String {
        switch self {
        case .off: "Incognito off"
        case .activityOnly: "Activity paused"
        case .full: "Progress and tracking paused"
        }
    }

    var recordsActivity: Bool { self == .off }
    var savesProgress: Bool { self != .full }
    var updatesTrackers: Bool { self != .full }
}

struct ReaderSettings: Sendable {
    static let incognitoModeKey = "reader.incognitoMode"
    static let standard = ReaderSettings()

    private enum Key {
        static let dim = "reader.dim"
        static let grayscale = "reader.grayscale"
        static let warmth = "reader.warmth"
        static let keepScreenOn = "reader.keepScreenOn"
        static let chromeTint = "reader.chromeTint"
        static let horizontalPadding = "reader.horizontalPadding"
        static let autoScrollSpeed = "reader.autoScrollSpeed"
        static let autoAdvanceInterval = "reader.autoAdvanceInterval"
        static let prefetchCount = "reader.prefetchCount"
        static let tapZone = "reader.tapZone"
        static let tapZonesReversed = "reader.tapZonesReversed"
        static let incognitoMode = ReaderSettings.incognitoModeKey
    }

    private nonisolated(unsafe) let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var dim: Double {
        get { defaults.double(forKey: Key.dim) }
        nonmutating set { defaults.set(newValue, forKey: Key.dim) }
    }

    var grayscale: Bool {
        get { defaults.bool(forKey: Key.grayscale) }
        nonmutating set { defaults.set(newValue, forKey: Key.grayscale) }
    }

    var warmth: Double {
        get { defaults.double(forKey: Key.warmth) }
        nonmutating set { defaults.set(newValue, forKey: Key.warmth) }
    }

    var keepScreenOn: Bool {
        get { defaults.bool(forKey: Key.keepScreenOn) }
        nonmutating set { defaults.set(newValue, forKey: Key.keepScreenOn) }
    }

    var chromeTint: Double {
        get {
            defaults.object(forKey: Key.chromeTint) as? Double
                ?? ReaderConfiguration.Defaults.chromeTint
        }
        nonmutating set { defaults.set(newValue, forKey: Key.chromeTint) }
    }

    var horizontalPadding: CGFloat {
        get { defaults.object(forKey: Key.horizontalPadding) as? CGFloat ?? 0 }
        nonmutating set { defaults.set(newValue, forKey: Key.horizontalPadding) }
    }

    var autoScrollSpeed: CGFloat {
        get {
            let stored =
                defaults.object(forKey: Key.autoScrollSpeed) as? CGFloat
                ?? ReaderConfiguration.Defaults.autoScrollSpeed

            return min(
                max(ReaderConfiguration.Defaults.minAutoScrollSpeed, stored),
                ReaderConfiguration.Defaults.maxAutoScrollSpeed
            )
        }
        nonmutating set { defaults.set(newValue, forKey: Key.autoScrollSpeed) }
    }

    var autoAdvanceInterval: TimeInterval {
        get {
            let stored =
                defaults.object(forKey: Key.autoAdvanceInterval) as? TimeInterval
                ?? ReaderConfiguration.Defaults.autoAdvanceInterval

            return min(
                max(ReaderConfiguration.Defaults.minAutoAdvanceInterval, stored),
                ReaderConfiguration.Defaults.maxAutoAdvanceInterval
            )
        }
        nonmutating set { defaults.set(newValue, forKey: Key.autoAdvanceInterval) }
    }

    var prefetchCount: Int {
        get {
            let stored =
                defaults.object(forKey: Key.prefetchCount) as? Int
                ?? ReaderConfiguration.Defaults.prefetchCount

            return min(
                max(ReaderConfiguration.Defaults.minPrefetchCount, stored),
                ReaderConfiguration.Defaults.maxPrefetchCount
            )
        }
        nonmutating set { defaults.set(newValue, forKey: Key.prefetchCount) }
    }

    var tapZone: ReaderTapZones.Layout {
        get {
            defaults.string(forKey: Key.tapZone)
                .flatMap(ReaderTapZones.Layout.init(rawValue:)) ?? .edge
        }
        nonmutating set { defaults.set(newValue.rawValue, forKey: Key.tapZone) }
    }

    var tapZonesReversed: Bool {
        get { defaults.bool(forKey: Key.tapZonesReversed) }
        nonmutating set { defaults.set(newValue, forKey: Key.tapZonesReversed) }
    }

    var incognitoMode: IncognitoMode {
        get {
            defaults.string(forKey: Key.incognitoMode)
                .flatMap(IncognitoMode.init(rawValue:)) ?? .off
        }
        nonmutating set { defaults.set(newValue.rawValue, forKey: Key.incognitoMode) }
    }
}
