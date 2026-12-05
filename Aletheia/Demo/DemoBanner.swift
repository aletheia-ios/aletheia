//
//  DemoBanner.swift
//  Aletheia
//
//  Created by Angelo Carasig on 10/11/2026.
//

#if DEBUG
    import Foundation

    extension DemoMode {
        static let bannerFlag = "AletheiaDemoBanner"

        static var banner: String? { UserDefaults.standard.string(forKey: bannerFlag) }

        static func shows(_ name: String) -> Bool {
            banner?.split(separator: ",").contains { $0 == name } == true
        }
    }
#endif
