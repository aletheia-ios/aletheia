//
//  String+Attributed.swift
//  Aletheia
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

    func toSynopsis(links: Bool = true) -> AttributedString {
        var text = synopsisMarkdown.toAttributed()
        if !links { text.link = nil }
        return text
    }

    var synopsisMarkdown: String {
        let text = replacing("\r\n", with: "\n")
            .replacing("\r", with: "\n")
            .replacing(/\\+n/, with: "\n")
            .replacing(/(?i)<br\s*\/?>/, with: "\n")
            .replacing(/(?i)<\/p>/, with: "\n\n")
            .replacing(/(?is)<(b|strong)>\s*(.*?)\s*<\/\1>/) { "**\($0.output.2)**" }
            .replacing(/(?is)<(i|em)>\s*(.*?)\s*<\/\1>/) { "*\($0.output.2)*" }
            .replacing(/(?i)<\/?(p|u|s|span|div|font|a|b|strong|i|em)(\s[^>]*)?>/, with: "")
            .replacing(/&(#[0-9]+|#[xX][0-9a-fA-F]+|[a-zA-Z]+);/) {
                Self.entity($0.output.1) ?? String($0.output.0)
            }

        return text.split(separator: "\n", omittingEmptySubsequences: false)
            .map { line -> String in
                if line.wholeMatch(of: /\s*([-*_])(\s*\1){2,}\s*/) != nil { return "" }
                if let heading = line.wholeMatch(of: /\s*#{1,6}\s+(.+?)[\s#]*/) {
                    return "**\(heading.output.1)**"
                }
                return String(line)
                    .replacing(/^\s*>\s?/, with: "")
                    .replacing(/^\s*[-*+]\s+/, with: "\u{2022} ")
                    .replacing(/\s+$/, with: "")
            }
            .joined(separator: "\n")
            .replacing(/\n{3,}/, with: "\n\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static let entities: [Substring: String] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ",
        "hellip": "\u{2026}", "mdash": "\u{2014}", "ndash": "\u{2013}", "trade": "\u{2122}",
        "lsquo": "\u{2018}", "rsquo": "\u{2019}", "ldquo": "\u{201C}", "rdquo": "\u{201D}",
    ]

    private static func entity(_ name: Substring) -> String? {
        guard name.hasPrefix("#") else { return entities[name] }
        let hex = name.dropFirst().first?.lowercased() == "x"
        let digits = name.dropFirst(hex ? 2 : 1)
        return UInt32(digits, radix: hex ? 16 : 10).flatMap(Unicode.Scalar.init).map {
            String(Character($0))
        }
    }
}
