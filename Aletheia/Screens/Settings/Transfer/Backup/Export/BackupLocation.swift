//
//  BackupLocation.swift
//  Aletheia
//
//  Created by Angelo Carasig on 4/9/2026.
//

import Foundation

enum BackupLocation {
    enum Health: Equatable {
        case unset
        case folder(name: String)
        case unreachable(name: String?)
    }

    enum Failure: Error {
        case unset
        case unreachable
    }

    static func withFolder<T>(_ body: (URL) throws -> T) throws -> T {
        guard isChosen else { throw Failure.unset }
        guard let url = resolved() else { throw Failure.unreachable }

        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }

        return try body(url)
    }

    static var health: Health {
        guard isChosen else { return .unset }

        guard let url = resolved() else {
            return .unreachable(
                name: UserDefaults.standard.string(forKey: Preferences.Key.backupFolderName)
            )
        }

        return .folder(name: url.lastPathComponent)
    }

    static var isUnreachableNow: Bool {
        if case .unreachable = health { return true }
        return false
    }

    static var isChosen: Bool {
        UserDefaults.standard.data(forKey: Preferences.Key.backupFolder) != nil
    }

    static func choose(_ url: URL) throws {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }

        let data = try url.bookmarkData(
            options: .minimalBookmark,
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )

        UserDefaults.standard.set(data, forKey: Preferences.Key.backupFolder)
        UserDefaults.standard.set(url.lastPathComponent, forKey: Preferences.Key.backupFolderName)
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: Preferences.Key.backupFolder)
        UserDefaults.standard.removeObject(forKey: Preferences.Key.backupFolderName)
    }

    private static func resolved() -> URL? {
        guard let data = UserDefaults.standard.data(forKey: Preferences.Key.backupFolder) else {
            return nil
        }

        var stale = false
        guard
            let url = try? URL(
                resolvingBookmarkData: data,
                options: [],
                relativeTo: nil,
                bookmarkDataIsStale: &stale
            )
        else { return nil }

        if stale { try? choose(url) }

        return url
    }
}
