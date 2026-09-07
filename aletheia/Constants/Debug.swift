//
//  Debug.swift
//  aletheia
//
//  Created by Angelo Carasig on 7/9/2026.
//

import Foundation

#if DEBUG
    extension Constants {
        enum Debug {
            static let wipesLibraryOnLaunch = false

            static let wipesSourcesOnLaunch = false

            static let skipsCoverDownloads = false

            static var wipesAnything: Bool { wipesLibraryOnLaunch || wipesSourcesOnLaunch }
        }
    }
#endif
