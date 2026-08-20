//
//  Normalise.swift
//  aletheia
//
//  Created by Angelo Carasig on 14/8/2026.
//

import Foundation

enum Normalise {
    static func key(_ value: String) -> String {
        let decomposed = value.decomposedStringWithCompatibilityMapping

        let stripped = String(
            String.UnicodeScalarView(
                decomposed.unicodeScalars.filter {
                    $0.properties.canonicalCombiningClass == .notReordered
                }))

        let folded = stripped.folding(options: .caseInsensitive, locale: nil)

        var out = String()
        out.reserveCapacity(folded.utf8.count)
        var pendingSpace = false
        for scalar in folded.unicodeScalars {
            if isWord(scalar) {
                if pendingSpace, !out.isEmpty { out.unicodeScalars.append(" ") }
                pendingSpace = false
                out.unicodeScalars.append(scalar)
            } else {
                pendingSpace = true
            }
        }
        return out
    }

    private static func isWord(_ scalar: Unicode.Scalar) -> Bool {
        scalar.properties.isAlphabetic
            || scalar.properties.numericType != nil
            || scalar == "_"
    }
}
