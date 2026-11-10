//
//  BrailleText.swift
//  Aletheia
//
//  Created by Angelo Carasig on 17/9/2026.
//

import SwiftUI

struct BrailleText: View {
    let text: String

    var body: some View {
        Text(verbatim: Self.encode(text))
            .accessibilityLabel("Locked collection")
    }

    private static let letters: [Character: Character] = [
        "a": "⠁", "b": "⠃", "c": "⠉", "d": "⠙", "e": "⠑", "f": "⠋", "g": "⠛",
        "h": "⠓", "i": "⠊", "j": "⠚", "k": "⠅", "l": "⠇", "m": "⠍", "n": "⠝",
        "o": "⠕", "p": "⠏", "q": "⠟", "r": "⠗", "s": "⠎", "t": "⠞", "u": "⠥",
        "v": "⠧", "w": "⠺", "x": "⠭", "y": "⠽", "z": "⠵",
    ]

    private static let digits: [Character: Character] = [
        "1": "⠁", "2": "⠃", "3": "⠉", "4": "⠙", "5": "⠑",
        "6": "⠋", "7": "⠛", "8": "⠓", "9": "⠊", "0": "⠚",
    ]

    private static let numberSign: Character = "⠼"
    private static let blank: UInt32 = 0x2800
    private static let patterns: UInt32 = 63

    static func encode(_ text: String) -> String {
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        var result = ""
        var inNumber = false

        for character in folded {
            if character.isWhitespace {
                result.append(character)
                inNumber = false
            } else if let cell = digits[character] {
                if !inNumber { result.append(numberSign) }
                result.append(cell)
                inNumber = true
            } else if let cell = letters[character] {
                result.append(cell)
                inNumber = false
            } else {
                result.append(stand(in: character))
                inNumber = false
            }
        }
        return result
    }

    private static func stand(in character: Character) -> Character {
        let value = character.unicodeScalars.reduce(UInt32(0)) { $0 &+ $1.value }
        let cell = blank + value % patterns + 1
        return Character(UnicodeScalar(cell) ?? "⠿")
    }
}
