//
//  NHentaiSource+Mapping.swift
//  aletheia
//
//  Created by Angelo Carasig on 8/8/2026.
//

import Foundation

extension NHentaiSource {
    static func detail(from gallery: Gallery) -> SeriesDetail {
        let names =
            gallery.title.pretty.map { titles($0, language: language(from: gallery.tags)) } ?? []
        let title = names.first ?? gallery.title.english ?? gallery.title.japanese ?? "Untitled"
        let alternates =
            (Array(names.dropFirst())
            + [gallery.title.english, gallery.title.japanese].compactMap { $0 })
            .filter { !$0.isEmpty && $0 != title }

        return SeriesDetail(
            slug: String(gallery.id),
            title: title,
            altTitles: alternates,
            synopsis: "",
            url: URL(string: "https://nhentai.net/g/\(gallery.id)/")!,
            classification: .Explicit,
            publication: .Completed,
            covers: gallery.cover.map { [thumbs.appendingPathComponent($0.path)] } ?? [],
            tags: tags(from: gallery.tags),
            authors: authors(from: gallery.tags)
        )
    }

    static func detail(from entry: Archived) -> SeriesDetail {
        let names =
            entry.title.pretty.map { titles($0, language: language(from: entry.tags)) } ?? []
        let title = names.first ?? entry.title.english ?? entry.title.japanese ?? "Untitled"
        let alternates =
            (Array(names.dropFirst())
            + [entry.title.english, entry.title.japanese].compactMap { $0 })
            .filter { !$0.isEmpty && $0 != title }

        let covers =
            entry.mediaId.flatMap { media in
                thumbs.appendingPathComponent("galleries/\(media)/cover.webp")
            }.map { [$0] } ?? []

        return SeriesDetail(
            slug: String(entry.id),
            title: title,
            altTitles: alternates,
            synopsis: "",
            url: URL(string: "https://nhentai.net/g/\(entry.id)/")!,
            classification: .Explicit,
            publication: .Completed,
            covers: covers,
            tags: tags(from: entry.tags),
            authors: authors(from: entry.tags)
        )
    }

    private static let tagTypes: Set<String> = ["tag", "parody", "character", "group"]

    private static func tags(from tags: [Tag]) -> [String] {
        tags.filter { tagTypes.contains($0.type) }.map { titled($0.name) }
    }

    private static func authors(from tags: [Tag]) -> [String] {
        let artists = tags.filter { $0.type == "artist" }.map { titled($0.name) }
        if !artists.isEmpty { return artists }
        return tags.filter { $0.type == "group" }.map { titled($0.name) }
    }

    static func titles(_ pretty: String, language: LanguageCode) -> [String] {
        guard let bar = pretty.firstIndex(of: "|") else { return [pretty] }

        let original = pretty[..<bar].trimmingCharacters(in: .whitespaces)
        let translated = pretty[pretty.index(after: bar)...].trimmingCharacters(in: .whitespaces)
        guard !original.isEmpty, !translated.isEmpty else { return [pretty] }

        return language == .japanese ? [original, translated] : [translated, original]
    }

    static func stripped(_ composite: String) -> String {
        var text = composite
        for pattern in [#"\[[^\[\]]*\]"#, #"\([^()]*\)"#, #"\{[^{}]*\}"#] {
            var previous: String
            repeat {
                previous = text
                text = text.replacingOccurrences(
                    of: pattern, with: " ", options: .regularExpression)
            } while text != previous
        }

        let name =
            text
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? composite : name
    }

    static func language(from tags: [Tag]) -> LanguageCode {
        let names = Set(tags.filter { $0.type == "language" }.map(\.name))
        if names.contains("japanese") { return .japanese }
        if names.contains("chinese") { return .chinese }
        return .english
    }

    enum Namespace {
        static let japanese = 6346
        static let chinese = 29963
    }

    static func language(from ids: [Int]) -> LanguageCode {
        let ids = Set(ids)
        if ids.contains(Namespace.japanese) { return .japanese }
        if ids.contains(Namespace.chinese) { return .chinese }
        return .english
    }
}
