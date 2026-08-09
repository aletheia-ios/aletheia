//
//  String+Attributed.swift
//  aletheia
//
//  Created by Angelo Carasig on 9/8/2026.
//

import Foundation

extension String {
    private static let attributedCap = 100_000

    func toAttributed() -> AttributedString {
        guard count <= Self.attributedCap else { return AttributedString(self) }
        let options = AttributedString.MarkdownParsingOptions(
            interpretedSyntax: .inlineOnlyPreservingWhitespace
        )
        return (try? AttributedString(markdown: self, options: options)) ?? AttributedString(self)
    }
}
