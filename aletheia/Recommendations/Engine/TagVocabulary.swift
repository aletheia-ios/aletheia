//
//  TagVocabulary.swift
//  aletheia
//
//  Created by Angelo Carasig on 14/8/2026.
//

import Foundation

struct TagVocabulary: Sendable {
    struct Sparse: Sendable {
        let columns: [Int]
        let values: [Float]
    }

    private let column: [String: Int]
    private let name: [String]
    private let aliases: [String: String]

    private let canonicalBox = Once<[String: String]>()

    private var canonical: [String: String] {
        canonicalBox.value {
            var lookup: [String: String] = [:]
            for raw in column.keys where !raw.hasPrefix("^") {
                lookup[Normalise.key(raw)] = raw
            }
            for (from, to) in aliases {
                lookup[Normalise.key(from)] = to
            }
            return lookup
        }
    }
    private let ancestors: [String: [String]]
    private let idf: [Float]
    private let weights: [String: Float]
    private let typeWords: [String: String]
    private let decay: Float

    var size: Int { name.count }

    private struct Document: Decodable {
        let vocab: [String: Int]
        let idf: [Float]
        let ancestors: [String: [String]]
        let tagAliases: [String: String]
        let typeWords: [String: String]
        let tagWeights: [String: Float]
    }

    init(bundle: ModelBundle) throws {
        guard let url = Foundation.Bundle.main.url(forResource: "tagvocab", withExtension: "json") else {
            throw RecommenderError.malformed(file: "tagvocab.json", reason: "not in the bundle")
        }
        let doc: Document
        do {
            doc = try JSONDecoder().decode(Document.self, from: try Data(contentsOf: url))
        } catch {
            throw RecommenderError.malformed(file: "tagvocab.json",
                                             reason: String(describing: error))
        }
        guard doc.idf.count == doc.vocab.count else {
            throw RecommenderError.malformed(file: "tagvocab.json",
                                             reason: "idf and vocab disagree")
        }

        column = doc.vocab
        var names = [String](repeating: "", count: doc.vocab.count)
        for (raw, index) in doc.vocab where index < names.count { names[index] = raw }
        name = names

        aliases = doc.tagAliases
        ancestors = doc.ancestors
        idf = doc.idf
        weights = doc.tagWeights
        typeWords = doc.typeWords
        decay = bundle.manifest.constants.ancestorDecay
    }

    func encode(_ tags: [String], strengths: [String: String] = [:]) -> Sparse {
        var counts: [Int: Float] = [:]

        for tag in tags {
            guard let raw = canonical[Normalise.key(tag)] else { continue }
            let weight = strengths[tag].flatMap { weights[$0] } ?? 1
            if let index = column[raw] {
                counts[index, default: 0] += weight
            }
            for (depth, ancestor) in (ancestors[raw] ?? []).enumerated() {
                guard let index = column["^" + ancestor] else { continue }
                counts[index, default: 0] += weight * powf(decay, Float(depth + 1))
            }
        }

        var columns = [Int]()
        var values = [Float]()
        var norm: Float = 0
        for index in counts.keys.sorted() {
            let count = counts[index] ?? 0
            guard count > 0 else { continue }
            let value = (1 + logf(count)) * idf[index]
            columns.append(index)
            values.append(value)
            norm += value * value
        }
        if norm > 0 {
            let scale = 1 / norm.squareRoot()
            for i in values.indices { values[i] *= scale }
        }
        return Sparse(columns: columns, values: values)
    }

    func names(for columns: [Int]) -> [String] {
        columns.compactMap { index in
            guard index < name.count else { return nil }
            let raw = name[index]
            return raw.hasPrefix("^") ? nil : raw
        }
    }

    func hints(in text: String) -> Set<String> {
        let key = Normalise.key(text)
        var found: Set<String> = []
        for (word, type) in typeWords where key.contains(Normalise.key(word)) {
            found.insert(type)
        }
        return found
    }
}

final class Once<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Value?

    func value(_ build: () -> Value) -> Value {
        lock.lock()
        defer { lock.unlock() }
        if let stored { return stored }
        let made = build()
        stored = made
        return made
    }
}
