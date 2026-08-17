//
//  App.swift
//  aletheia
//
//  Created by Angelo Carasig on 18/7/2026.
//

import Foundation

extension Constants {
    enum Tasks {
        static let refresh = "moe.aletheia.refresh"

        static let scheduledRefresh = "moe.aletheia.refresh.scheduled"

        static let downloads = "moe.aletheia.downloads"
    }

    enum App {
        static let identifier = "group.moe.aletheia"

        static let name = "Aletheia"

        static var isPreview: Bool {
            Bundle.main.bundlePath.contains("/Previews/")
        }
    }
}
