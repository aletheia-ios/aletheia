//
//  ShimmerPlaceholderTests.swift
//  Tests
//
//  Created by Angelo Carasig on 2/12/2026.
//

import Foundation
import Testing

@Suite("ShimmerPlaceholder")
struct ShimmerPlaceholderTests {
    static func matches(in sources: [String: String]) -> [String] {
        sources.sorted { $0.key < $1.key }.flatMap { path, contents in
            contents
                .components(separatedBy: "\n")
                .enumerated()
                .filter { $0.element.contains(".placeholder {") && $0.element.contains("shimmer()") }
                .map { "\(path):\($0.offset + 1)" }
        }
    }

    static func sources() throws -> [String: String] {
        let root = URL(filePath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let folder = root.appending(path: "Aletheia").resolvingSymlinksInPath()
        let base = folder.path(percentEncoded: false)
        guard let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil) else {
            throw CocoaError(.fileReadNoSuchFile)
        }

        var sources: [String: String] = [:]
        for case let url as URL in files where url.pathExtension == "swift" {
            let file = url.resolvingSymlinksInPath()
            let path = String(file.path(percentEncoded: false).dropFirst(base.count + 1))
            sources[path] = try String(contentsOf: file, encoding: .utf8)
        }
        return sources
    }

    @Test func onlyCoverImageShimmersAPlaceholder() throws {
        #expect(
            try Self.matches(in: Self.sources()).map { found in
                String(found.prefix { $0 != ":" })
            } == ["Components/CoverImage.swift"])
    }

    @Test func findsARawShimmerPlaceholder() {
        let sources = [
            "Screens/Raw.swift": "Text(\"a\")\n            .placeholder { Placeholder.shimmer() }\nText(\"c\")",
            "Screens/Plain.swift": ".placeholder { Placeholder }",
        ]
        #expect(Self.matches(in: sources) == ["Screens/Raw.swift:2"])
    }
}
