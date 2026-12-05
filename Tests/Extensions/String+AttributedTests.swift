//
//  String+AttributedTests.swift
//  Tests
//
//  Created by Angelo Carasig on 23/10/2026.
//

import Foundation
import Testing

@testable import Aletheia

@Suite("String+Attributed")
struct StringAttributedTests {

    @Test
    func htmlBecomesMarkdown() {
        let synopsis =
            "<i>Soft BL Short Story Collection </i><br><br>\n1. <b>Cheotsarang</b> (<u>first</u>)"

        let cleaned = synopsis.synopsisMarkdown

        #expect(cleaned == "*Soft BL Short Story Collection*\n\n1. **Cheotsarang** (first)")
    }

    @Test
    func storyBracketsSurvive() {
        let synopsis =
            "<You have obtained Friendly Plant Lv.1> <You have obtained Blessing of XXX Lv.1>"

        let cleaned = synopsis.synopsisMarkdown

        #expect(cleaned == synopsis)
    }

    @Test
    func entitiesAreDecoded() {
        let synopsis = "powers &amp; an enemy &#039;menace&#x27; &lt;3 &bogus;"

        let cleaned = synopsis.synopsisMarkdown

        #expect(cleaned == "powers & an enemy 'menace' <3 &bogus;")
    }

    @Test
    func blocksAreRewritten() {
        let synopsis =
            "Story.\n\n---\n\n## Notes\n- Includes 1 extra chapter.\n> Based on the shorts\n___"

        let cleaned = synopsis.synopsisMarkdown

        #expect(
            cleaned
                == "Story.\n\n**Notes**\n\u{2022} Includes 1 extra chapter.\nBased on the shorts")
    }

    @Test
    func whitespaceIsNormalised() {
        let synopsis =
            "\"Never forgive me.\"\r\nMargret\\\\n\\\\nBoth of them  \n  \n\n\n(Source: Mangadex)  "

        let cleaned = synopsis.synopsisMarkdown

        #expect(cleaned == "\"Never forgive me.\"\nMargret\n\nBoth of them\n\n(Source: Mangadex)")
    }

    @Test
    func inlineMarkdownIsRendered() {
        let synopsis =
            "**Don't judge a book.** *Source: Webtoon* thirty-\\*BEEP\\* [Yen Press](https://yenpress.com)"

        let text = synopsis.toSynopsis()

        #expect(
            String(text.characters) == "Don't judge a book. Source: Webtoon thirty-*BEEP* Yen Press"
        )
        #expect(text.runs.contains { $0.link == URL(string: "https://yenpress.com") })
    }

    @Test
    func previewsDropLinks() {
        let synopsis = "**Original Webtoon:** [Naver Webtoon](https://comic.naver.com)"

        let text = synopsis.toSynopsis(links: false)

        #expect(String(text.characters) == "Original Webtoon: Naver Webtoon")
        #expect(!text.runs.contains { $0.link != nil })
    }
}
