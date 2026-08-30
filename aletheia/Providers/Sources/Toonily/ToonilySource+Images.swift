//
//  ToonilySource+Images.swift
//  aletheia
//
//  Created by Angelo Carasig on 9/8/2026.
//

import Foundation
import SwiftSoup

extension ToonilySource {
    static func imageURL(from element: Element) throws -> URL? {
        for attribute in ["data-src", "data-lazy-src", "data-cfsrc", "data-manga-src", "src"] {
            let value = try element.attr(attribute).trimmingCharacters(in: .whitespacesAndNewlines)
            if !value.isEmpty, let url = URL(string: value) { return url }
        }
        return nil
    }

    static func fullResolution(_ url: URL) -> URL {
        let string = url.absoluteString
        guard let match = string.firstMatch(of: /-\d+x\d+(?=\.\w+$)/) else { return url }
        var stripped = string
        stripped.removeSubrange(match.range)
        return URL(string: stripped) ?? url
    }
}
