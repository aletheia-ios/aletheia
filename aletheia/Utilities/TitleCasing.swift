//
//  TitleCasing.swift
//  aletheia
//
//  Created by Angelo Carasig on 5/9/2026.
//

import Foundation

enum TitleCasing {
    static func suggestion(for value: String) -> String {
        var characters = Array(value)
        let words = words(in: characters)
        guard !words.isEmpty else { return value }

        for (index, word) in words.enumerated() {
            let capitalized: Bool
            if word.continues {
                capitalized = false
            } else if word.opensClause || index == 0 {
                capitalized = true
            } else {
                capitalized = !minor.contains(String(characters[word.range]).lowercased())
            }

            recase(&characters, in: word.range, capitalized: capitalized)
        }

        return String(characters)
    }

    private struct Word {
        let range: Range<Int>
        let continues: Bool
        let opensClause: Bool
    }

    private static let joiners: Set<Character> = ["-", "'", "\u{2019}"]

    private static let openers: Set<Character> = [
        ":", ";", ".", "!", "?", "(", "[", "{", "\"", "/", "|", "~",
        "\u{201C}", "\u{2013}", "\u{2014}",
    ]

    private static let minor: Set<String> = [
        "a", "an", "and", "as", "at", "but", "by", "for", "from", "if", "in",
        "into", "nor", "of", "on", "onto", "or", "over", "per", "so", "the",
        "to", "up", "via", "vs", "with", "yet",
        "de", "e", "ga", "ka", "kara", "mo", "na", "ne", "ni", "no", "o",
        "wa", "wo", "ya", "yori",
    ]

    private static func words(in characters: [Character]) -> [Word] {
        var words: [Word] = []
        var separator: [Character] = []
        var index = 0

        while index < characters.count {
            let character = characters[index]
            guard character.isLetter || character.isNumber else {
                separator.append(character)
                index += 1
                continue
            }

            let start = index
            while index < characters.count,
                characters[index].isLetter || characters[index].isNumber
            {
                index += 1
            }

            words.append(
                Word(
                    range: start..<index,
                    continues: !words.isEmpty && separator.allSatisfy(joiners.contains),
                    opensClause: separator.contains(where: openers.contains)
                )
            )
            separator = []
        }

        return words
    }

    private static func recase(
        _ characters: inout [Character],
        in range: Range<Int>,
        capitalized: Bool
    ) {
        var leading = capitalized

        for index in range {
            let character = characters[index]
            guard character.isCased else { continue }

            let replacement = leading ? character.uppercased() : character.lowercased()
            leading = false

            guard replacement.count == 1, let scalar = replacement.first else { continue }
            characters[index] = scalar
        }
    }
}
