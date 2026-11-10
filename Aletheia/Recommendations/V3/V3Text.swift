//
//  V3Text.swift
//  Aletheia
//
//  Created by Angelo Carasig on 6/10/2026.
//

import Foundation

enum V3Text {
    static func normalise(_ text: String) -> String {
        let decomposed = text.decomposedStringWithCompatibilityMapping
        var kept = String.UnicodeScalarView()
        for scalar in decomposed.unicodeScalars
        where scalar.properties.generalCategory != .nonspacingMark {
            kept.append(scalar)
        }
        let folded = String(kept).folding(options: .caseInsensitive, locale: nil)
        return folded.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    private static let word = try! NSRegularExpression(pattern: "[\\p{L}\\p{N}_]+")

    static func words(_ text: String) -> [String] {
        let normalised = normalise(text)
        var out: [String] = []
        let range = NSRange(normalised.startIndex..., in: normalised)
        for match in word.matches(in: normalised, range: range) {
            guard let run = Range(match.range, in: normalised) else { continue }
            let scalars = Array(normalised[run].unicodeScalars)
            if scalars.contains(where: isCJK) {
                for i in 0..<max(scalars.count - 1, 1) {
                    out.append(
                        String(String.UnicodeScalarView(scalars[i..<min(i + 2, scalars.count)])))
                }
            } else if scalars.count > 1, !scalars.allSatisfy(isDigit) {
                out.append(String(String.UnicodeScalarView(scalars)))
            }
        }
        return out
    }

    static func fnv1a64(_ text: String) -> (Int32, Int32) {
        var hash: UInt64 = 0xCBF2_9CE4_8422_2325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01B3
        }
        return (
            Int32(bitPattern: UInt32(hash >> 32)),
            Int32(bitPattern: UInt32(hash & 0xFFFF_FFFF))
        )
    }

    static func key(_ text: String) -> (Int32, Int32) {
        fnv1a64(normalise(text))
    }

    static func codePointOrder(_ words: Set<String>) -> [String] {
        words.sorted { $0.utf8.lexicographicallyPrecedes($1.utf8) }
    }

    private static func isCJK(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x3040...0x30FF, 0x3400...0x4DBF, 0x4E00...0x9FFF, 0xAC00...0xD7AF: true
        default: false
        }
    }

    private static func isDigit(_ scalar: Unicode.Scalar) -> Bool {
        scalar.properties.numericType == .decimal || scalar.properties.numericType == .digit
    }
}
