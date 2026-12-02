//
//  ReaderSettings.swift
//  Aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import Foundation

enum IncognitoMode: String, CaseIterable, Hashable, Identifiable, Sendable {
    case off
    case keepingProgress = "activityOnly"
    case strict = "full"

    var id: Self { self }

    var summary: String {
        switch self {
        case .off:
            "Read without saving progress or stats, or updating trackers."
        case .keepingProgress:
            "Progress and trackers still update, but what you read is not counted in your stats. Saved panels and Mark as Completed are always kept."
        case .strict:
            "Progress, stats and trackers aren't saved while you read. Saved panels and Mark as Completed are always kept."
        }
    }

    var status: String {
        switch self {
        case .off: "Off"
        case .keepingProgress: "Not counting your stats"
        case .strict: "Not saving progress or trackers"
        }
    }

    var symbol: String {
        self == .strict ? "sunglasses.fill" : "sunglasses"
    }

    var isOn: Bool {
        get { self != .off }
        set {
            guard newValue != isOn else { return }
            self = newValue ? .strict : .off
        }
    }

    var keepsProgress: Bool {
        get { self == .keepingProgress }
        set {
            guard self != .off else { return }
            self = newValue ? .keepingProgress : .strict
        }
    }

    var recordsActivity: Bool { self == .off }
    var savesProgress: Bool { self != .strict }
    var updatesTrackers: Bool { self != .strict }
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

extension ReaderConfiguration {
    init(settings: ReaderSettings, mode: Orientation) {
        self.init()
        self.mode = mode
        dim = settings.dim
        grayscale = settings.grayscale
        warmth = settings.warmth
        keepScreenOn = settings.keepScreenOn
        chromeTint = settings.chromeTint
        prefetchCount = settings.prefetchCount
        horizontalPadding = settings.horizontalPadding
        autoScrollSpeed = settings.autoScrollSpeed
        autoAdvanceInterval = settings.autoAdvanceInterval
    }
}
