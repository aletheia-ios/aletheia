//
//  ModelPlans.swift
//  aletheia
//
//  Created by Angelo Carasig on 9/10/2026.
//

import Foundation

enum ModelPlans {
    nonisolated static func sweep() {
        guard
            let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first,
            let id = Bundle.main.bundleIdentifier
        else { return }
        sweep(
            caches.appending(path: id).appending(path: "com.apple.e5rt.e5bundlecache"),
            install: Bundle.main.bundleURL.path(percentEncoded: false))
    }

    nonisolated static func sweep(
        _ plans: URL, install: String, defaults: UserDefaults = .standard
    ) {
        guard defaults.string(forKey: Preferences.Key.modelPlansInstall) != install else { return }
        defaults.set(install, forKey: Preferences.Key.modelPlansInstall)

        let bytes = size(of: plans)
        guard bytes > 0 else { return }
        do {
            try FileManager.default.removeItem(at: plans)
            AppLog.shared.log(
                "swept stale model plans - \(bytes.formatted(.byteCount(style: .file))) freed",
                category: .app)
        } catch {
            AppLog.shared.log("model plan sweep failed - \(error)", level: .warning, category: .app)
        }
    }

    private nonisolated static func size(of directory: URL) -> Int64 {
        guard
            let files = FileManager.default.enumerator(
                at: directory, includingPropertiesForKeys: [.totalFileAllocatedSizeKey])
        else { return 0 }
        return files.compactMap { $0 as? URL }.reduce(0) { total, file in
            let size = try? file.resourceValues(forKeys: [.totalFileAllocatedSizeKey])
                .totalFileAllocatedSize
            return total + Int64(size ?? 0)
        }
    }
}
