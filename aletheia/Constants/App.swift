//
//  App.swift
//  aletheia
//
//  Created by Angelo Carasig on 18/7/2026.
//

import Foundation

extension Constants {
    enum App {
        static let identifier = "group.moe.aletheia"

        static var isPreview: Bool {
            Bundle.main.bundlePath.contains("/Previews/")
        }
    }
}
