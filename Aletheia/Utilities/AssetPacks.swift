//
//  AssetPacks.swift
//  Aletheia
//
//  Created by Angelo Carasig on 5/9/2026.
//

import BackgroundAssets
import Foundation

enum AssetPacks {
    private static let legacy = ["protostar-v1", "orihime-v2", "bubble-detector-v1"]
    private static let caches = ["OrihimeModels", "BubbleDetector"]

    static var isSupported: Bool {
        #if targetEnvironment(simulator)
            false
        #else
            true
        #endif
    }

    static func removeLegacy() async {
        if let base = try? FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil,
            create: false)
        {
            for cache in caches {
                try? FileManager.default.removeItem(at: base.appending(path: cache))
            }
        }
        guard isSupported else { return }
        for id in legacy {
            guard
                let status = try? await AssetPackManager.shared.status(ofAssetPackWithID: id),
                status.contains(.downloaded)
            else { continue }
            do {
                try await AssetPackManager.shared.remove(assetPackWithID: id)
                AppLog.shared.log("removed legacy pack \(id)", category: .app)
            } catch {
                AppLog.shared.log(
                    "legacy pack \(id) removal failed - \(error)", level: .error, category: .app)
            }
        }
    }
}
