//
//  RecentSearches.swift
//  Aletheia
//
//  Created by Angelo Carasig on 13/8/2026.
//

import Foundation

struct RecentSearches: Sendable {
    let key: String

    static let titles = RecentSearches(key: Preferences.Key.recentSearches)
    static let stories = RecentSearches(key: Preferences.Key.recentStorySearches)

    private static let limit = 8
    private static let minimum = 2

    var entries: [String] {
        UserDefaults.standard.stringArray(forKey: key) ?? []
    }

    func record(_ query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= Self.minimum else { return }

        let lowered = trimmed.lowercased()
        var kept = entries.filter { !lowered.hasPrefix($0.lowercased()) }
        kept.insert(trimmed, at: 0)

        write(Array(kept.prefix(Self.limit)))
    }

    func remove(_ query: String) {
        write(entries.filter { $0 != query })
    }

    func clear() {
        write([])
    }

    private func write(_ entries: [String]) {
        UserDefaults.standard.set(entries, forKey: key)
    }
}
