//
//  OrihimeVirtualSeed.swift
//  aletheia
//
//  Created by Angelo Carasig on 21/8/2026.
//

import CoreGraphics
import Foundation

struct OrihimeVirtualSeed: Sendable {
    var title: String = ""
    var synopsis: String = ""
    var tagNames: [String] = []
    var year: Int?
    var coverImage: CGImage?
    var register: RegisterAxis = .general
}
