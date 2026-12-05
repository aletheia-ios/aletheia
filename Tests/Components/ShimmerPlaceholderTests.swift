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
        sources.sorted { $0.key < $1.key }.flatMap { path, contents -> [String] in
            let lines = contents.components(separatedBy: "\n")
            return lines.indices.compactMap { index in
                guard lines[index].contains(".placeholder {") else { return nil }
                let (body, end) = closure(in: lines, from: index)
                guard shimmers(body, in: lines), !guarded(lines, before: index, after: end) else {
                    return nil
                }
                return "\(path):\(index + 1)"
            }
        }
    }

    static func closure(in lines: [String], from start: Int) -> (body: String, end: Int) {
        let first = lines[start]
        let open: String.Index
        if let placeholder = first.range(of: ".placeholder"),
            let brace = first[placeholder.upperBound...].firstIndex(of: "{")
        {
            open = brace
        } else {
            open = first.firstIndex(of: "{") ?? first.startIndex
        }

        var depth = 0
        var opened = false
        var walked: [String] = []
        for index in start..<lines.count {
            let text = index == start ? String(first[open...]) : lines[index]
            var kept = ""
            for character in text {
                kept.append(character)
                if character == "{" {
                    depth += 1
                    opened = true
                } else if character == "}" {
                    depth -= 1
                }
                if opened && depth == 0 {
                    walked.append(kept)
                    return (walked.joined(separator: "\n"), index)
                }
            }
            walked.append(kept)
        }
        return (walked.joined(separator: "\n"), lines.count - 1)
    }

    static func shimmers(_ body: String, in lines: [String]) -> Bool {
        if body.contains("shimmer()") {
            return true
        }
        return identifiers(in: body).contains { identifier in
            guard
                let line = lines.firstIndex(where: {
                    $0.contains("var \(identifier): some View {")
                        || $0.contains("func \(identifier)(")
                })
            else {
                return false
            }
            return closure(in: lines, from: line).body.contains("shimmer()")
        }
    }

    static func identifiers(in body: String) -> [String] {
        body
            .split { !($0.isLetter || $0.isNumber || $0 == "_") }
            .map(String.init)
            .filter { $0.first?.isLetter == true }
    }

    static func guarded(_ lines: [String], before start: Int, after end: Int) -> Bool {
        let above = Array(
            lines.prefix(start).reversed().prefix {
                $0.trimmingCharacters(in: .whitespaces).hasPrefix(".")
            })
        let below = Array(
            lines.dropFirst(end + 1).prefix {
                $0.trimmingCharacters(in: .whitespaces).hasPrefix(".")
            })
        return (above + below).contains { $0.contains(".onFailure") }
    }

    static func sources() throws -> [String: String] {
        let root = URL(filePath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let folder = root.appending(path: "Aletheia").resolvingSymlinksInPath()
        let depth = folder.pathComponents.count
        guard
            let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)
        else {
            throw CocoaError(.fileReadNoSuchFile)
        }

        var sources: [String: String] = [:]
        for case let url as URL in files where url.pathExtension == "swift" {
            let file = url.resolvingSymlinksInPath()
            let path = file.pathComponents.dropFirst(depth).joined(separator: "/")
            sources[path] = try String(contentsOf: file, encoding: .utf8)
        }
        return sources
    }

    @Test func onlyCoverImageShimmersAPlaceholder() throws {
        let sources = try Self.sources()
        #expect(sources["Components/CoverImage.swift"] != nil)
        #expect(
            Self.matches(in: sources).filter { !$0.hasPrefix("Components/CoverImage.swift:") } == []
        )
    }

    @Test func findsARawShimmerPlaceholder() {
        let sources = [
            "Screens/Raw.swift": [
                "Text(\"a\")",
                "            .placeholder { Placeholder.shimmer() }",
                "Text(\"c\")",
            ].joined(separator: "\n"),
            "Screens/MultiLine.swift": [
                "KFImage(url)",
                "    .placeholder {",
                "        Rectangle()",
                "            .shimmer()",
                "    }",
                "    .fade(duration: 0.25)",
            ].joined(separator: "\n"),
            "Screens/Named.swift": [
                "KFImage(url)",
                "    .placeholder { Placeholder }",
                "",
                "private var Placeholder: some View {",
                "    Rectangle().shimmer()",
                "}",
            ].joined(separator: "\n"),
            "Screens/Guarded.swift": [
                "KFImage(url)",
                "    .placeholder { Placeholder.shimmer() }",
                "    .onFailure { _ in failed = true }",
            ].joined(separator: "\n"),
            "Screens/Plain.swift": [
                "KFImage(url)",
                "    .placeholder { Placeholder }",
                "private var Placeholder: some View {",
                "    Rectangle()",
                "}",
            ].joined(separator: "\n"),
        ]
        #expect(
            Self.matches(in: sources)
                == ["Screens/MultiLine.swift:2", "Screens/Named.swift:2", "Screens/Raw.swift:2"])
    }
}
