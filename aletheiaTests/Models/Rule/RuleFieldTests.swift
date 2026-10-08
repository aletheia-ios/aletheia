//
//  RuleFieldTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 8/10/2026.
//

import Testing
@testable import aletheia

@Suite("RuleField")
struct RuleFieldTests {

    @Test(arguments: [
            (RuleField.status, "planning", "Want to Read"),
            (.status, "completed", "Finished"),
            (.publication, "Hiatus", "Hiatus"),
            (.rating, "Unknown", "Unrated"),
            (.tracker, "anilist", "AniList"),
            (.language, "en", "English"),
            (.status, "someday", "someday"),
        ])
    func choiceLabel(field: RuleField, raw: String, expected: String) {
        let label = field.label(for: raw)

        #expect(label == expected)
    }
}
