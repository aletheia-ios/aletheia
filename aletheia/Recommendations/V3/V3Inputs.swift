//
//  V3Inputs.swift
//  aletheia
//
//  Created by Angelo Carasig on 6/10/2026.
//

import CoreGraphics
import CoreML
import Foundation
import SentencepieceTokenizer

struct V3Tag: Sendable, Hashable {
    let name: String
    let genre: Bool
}

struct V3Inputs {
    static let textLength = 256
    static let unknownYear: Int32 = -32768
    static let synopsisFloor = 30
    static let documentTags = 12

    static let patterns = [
        "\\bregress(?:ed|es|ion|or|ing)\\b|\\bsent back (?:in time|to the past)\\b|\\breturn(?:ed|s)? to (?:the past|his past|her past|\\d+ years (?:ago|earlier))\\b|\\bsecond chance at life\\b|\\bgo(?:es)? back in time\\b",
        "\\breincarnat\\w*|\\breborn (?:as|into|in)\\b",
        "\\btransmigrat\\w*|\\b(?:into|inside|in) (?:the|a|his|her|my) (?:favou?rite )?(?:novel|book|web ?novel|webtoon|game|otome game)\\b",
        "\\bisekai\\b|\\banother world\\b|\\b(?:transported|summoned) (?:to|into)\\b|\\bdifferent world\\b",
        "\\bvillainess\\b",
        "\\bvrmmo\\w*|\\bvirtual reality\\b|\\bgame world\\b|\\btrapped in (?:a|the) game\\b",
    ].map { try! NSRegularExpression(pattern: $0) }

    private(set) var arrays: [String: (shape: [Int], values: [Int32])] = [:]
    let cover: CGImage?

    init(
        _ seed: V3Seed,
        tags: [String: V3Tag],
        tokenizer: SentencepieceTokenizer,
        cover: CGImage?,
        ceiling: Int32
    ) throws {
        self.cover = cover
        let titles = seed.titles.filter {
            !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        let title = titles.first ?? ""
        let synopsis = seed.synopsis.trimmingCharacters(in: .whitespacesAndNewlines)

        hashes("title_hashes", titles.map(V3Text.key), 16)
        hashes("tag_hashes", seed.tags.map(V3Text.key), 64)
        hashes(
            "title_word_hashes",
            V3Text.codePointOrder(Set(titles.flatMap(V3Text.words))).map(V3Text.fnv1a64), 64)
        hashes(
            "primary_word_hashes",
            V3Text.codePointOrder(Set(V3Text.words(title))).map(V3Text.fnv1a64), 16)
        hashes("creator_hashes", seed.creators.map(V3Text.key), 16)
        hashes("publisher_hashes", [], 2)

        scalar("year", seed.year.map { Int32($0) } ?? Self.unknownYear)
        scalar("type", Self.index(of: seed.type))
        scalar("rating", Self.index(of: seed.classification))
        scalar("status", Self.index(of: seed.publication))
        scalar("chapters", seed.chapters.flatMap { $0 > 0 ? Int32($0) : nil } ?? -1)

        let lower = synopsis.lowercased()
        let range = NSRange(lower.startIndex..., in: lower)
        arrays["synopsis_flags"] = (
            [Self.patterns.count],
            Self.patterns.map { $0.firstMatch(in: lower, range: range) == nil ? 0 : 1 }
        )
        scalar("synopsis_chars", Int32(synopsis.unicodeScalars.count))

        var seen = Set<String>()
        var known: [V3Tag] = []
        for tag in seed.tags {
            let key = V3Text.normalise(tag)
            if let match = tags[key], seen.insert(key).inserted { known.append(match) }
        }
        let genres = known.filter(\.genre).map(\.name)
        let rest = known.filter { !$0.genre }.map(\.name).prefix(Self.documentTags)
        let document =
            "query: \(title). Genres: \(genres.joined(separator: ", ")). Tags: \(rest.joined(separator: ", "))."
            + (synopsis.unicodeScalars.count >= Self.synopsisFloor ? " \(synopsis)" : "")

        var ids: [Int32] = []
        var mask: [Int32] = []
        for text in [document, "query: \(synopsis)", "query: \(title)"] {
            let (i, m) = try Self.tokens(text.trimmingCharacters(in: .whitespaces), tokenizer)
            ids += i
            mask += m
        }
        arrays["text_ids"] = ([3, Self.textLength], ids)
        arrays["text_mask"] = ([3, Self.textLength], mask)

        scalar("has_cover", cover == nil ? 0 : 1)
        scalar("ceiling", ceiling)
    }

    func provider(imageConstraint: MLImageConstraint) throws -> MLDictionaryFeatureProvider {
        var features: [String: MLFeatureValue] = [:]
        for (name, array) in arrays {
            let multi = try MLMultiArray(
                shape: array.shape.map { NSNumber(value: $0) }, dataType: .int32)
            let pointer = multi.dataPointer.bindMemory(to: Int32.self, capacity: array.values.count)
            for (i, value) in array.values.enumerated() { pointer[i] = value }
            features[name] = MLFeatureValue(multiArray: multi)
        }
        features["image"] = try MLFeatureValue(
            cgImage: Self.coverImage(cover), constraint: imageConstraint)
        return try MLDictionaryFeatureProvider(dictionary: features)
    }

    static func tokens(_ text: String, _ tokenizer: SentencepieceTokenizer) throws -> (
        [Int32], [Int32]
    ) {
        let pieces = try tokenizer.encode(text).map { raw -> Int32 in
            switch raw {
            case 0: 3
            case 1: 0
            case 2: 2
            default: Int32(raw + 1)
            }
        }
        var ids: [Int32] = [0] + pieces.prefix(textLength - 2) + [2]
        var mask = [Int32](repeating: 1, count: ids.count)
        ids += [Int32](repeating: 1, count: textLength - ids.count)
        mask += [Int32](repeating: 0, count: textLength - mask.count)
        return (ids, mask)
    }

    static func coverImage(_ image: CGImage?) -> CGImage {
        let side = 256
        let context = CGContext(
            data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        context.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: side, height: side))
        if let image {
            let scale = CGFloat(side) / CGFloat(min(image.width, image.height))
            let width = CGFloat(image.width) * scale
            let height = CGFloat(image.height) * scale
            context.interpolationQuality = .high
            context.draw(
                image,
                in: CGRect(
                    x: (CGFloat(side) - width) / 2, y: (CGFloat(side) - height) / 2,
                    width: width, height: height))
        }
        return context.makeImage()!
    }

    private mutating func hashes(_ name: String, _ values: [(Int32, Int32)], _ count: Int) {
        var flat = [Int32](repeating: 0, count: count * 2)
        var seen = Set<Int64>()
        var i = 0
        for (high, low) in values where i < count && !(high == 0 && low == 0) {
            guard seen.insert(Int64(high) << 32 | Int64(UInt32(bitPattern: low))).inserted else {
                continue
            }
            flat[2 * i] = high
            flat[2 * i + 1] = low
            i += 1
        }
        arrays[name] = ([count, 2], flat)
    }

    private mutating func scalar(_ name: String, _ value: Int32) {
        arrays[name] = ([1], [value])
    }

    private static func index(of type: CatalogType) -> Int32 {
        switch type {
        case .manga: 0
        case .manhwa: 1
        case .manhua: 2
        case .oel: 3
        case .novel: 4
        case .other: 5
        }
    }

    private static func index(of classification: Classification) -> Int32 {
        switch classification {
        case .Safe, .Unknown: 0
        case .Suggestive: 1
        case .Explicit: 2
        }
    }

    private static func index(of publication: Publication) -> Int32 {
        switch publication {
        case .Ongoing: 0
        case .Completed: 1
        case .Hiatus, .Cancelled: 2
        case .Unknown: 3
        }
    }
}
