//
//  ReaderSettings.swift
//  aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import Foundation

enum ReaderSettings {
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
    }

    private static let defaults = UserDefaults.standard

    static var dim: Double {
        get { defaults.double(forKey: Key.dim) }
        set { defaults.set(newValue, forKey: Key.dim) }
    }

    static var grayscale: Bool {
        get { defaults.bool(forKey: Key.grayscale) }
        set { defaults.set(newValue, forKey: Key.grayscale) }
    }

    static var warmth: Double {
        get { defaults.double(forKey: Key.warmth) }
        set { defaults.set(newValue, forKey: Key.warmth) }
    }

    static var keepScreenOn: Bool {
        get { defaults.bool(forKey: Key.keepScreenOn) }
        set { defaults.set(newValue, forKey: Key.keepScreenOn) }
    }

    static var chromeTint: Double {
        get {
            defaults.object(forKey: Key.chromeTint) as? Double
                ?? ReaderConfiguration.Defaults.chromeTint
        }
        set { defaults.set(newValue, forKey: Key.chromeTint) }
    }

    static var horizontalPadding: CGFloat {
        get { defaults.object(forKey: Key.horizontalPadding) as? CGFloat ?? 0 }
        set { defaults.set(newValue, forKey: Key.horizontalPadding) }
    }

    static var autoScrollSpeed: CGFloat {
        get {
            let stored =
                defaults.object(forKey: Key.autoScrollSpeed) as? CGFloat
                ?? ReaderConfiguration.Defaults.autoScrollSpeed

            return min(
                max(ReaderConfiguration.Defaults.minAutoScrollSpeed, stored),
                ReaderConfiguration.Defaults.maxAutoScrollSpeed
            )
        }
        set { defaults.set(newValue, forKey: Key.autoScrollSpeed) }
    }

    static var autoAdvanceInterval: TimeInterval {
        get {
            let stored =
                defaults.object(forKey: Key.autoAdvanceInterval) as? TimeInterval
                ?? ReaderConfiguration.Defaults.autoAdvanceInterval

            return min(
                max(ReaderConfiguration.Defaults.minAutoAdvanceInterval, stored),
                ReaderConfiguration.Defaults.maxAutoAdvanceInterval
            )
        }
        set { defaults.set(newValue, forKey: Key.autoAdvanceInterval) }
    }

    static var prefetchCount: Int {
        get {
            let stored =
                defaults.object(forKey: Key.prefetchCount) as? Int
                ?? ReaderConfiguration.Defaults.prefetchCount

            return min(
                max(ReaderConfiguration.Defaults.minPrefetchCount, stored),
                ReaderConfiguration.Defaults.maxPrefetchCount
            )
        }
        set { defaults.set(newValue, forKey: Key.prefetchCount) }
    }

    static var tapZone: ReaderTapZones.Layout {
        get {
            defaults.string(forKey: Key.tapZone)
                .flatMap(ReaderTapZones.Layout.init(rawValue:)) ?? .edge
        }
        set { defaults.set(newValue.rawValue, forKey: Key.tapZone) }
    }

    static var tapZonesReversed: Bool {
        get { defaults.bool(forKey: Key.tapZonesReversed) }
        set { defaults.set(newValue, forKey: Key.tapZonesReversed) }
    }
}
