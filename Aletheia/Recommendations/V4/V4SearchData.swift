//
//  V4SearchData.swift
//  Aletheia
//
//  Created by Angelo Carasig on 18/10/2026.
//

import Foundation
import GRDB

struct V4SearchData: Sendable {
    struct Postings: Sendable {
        let indptr: [Int32]
        let indices: [Int32]

        func rows(_ col: Int) -> ArraySlice<Int32> {
            indices[Int(indptr[col])..<Int(indptr[col + 1])]
        }

        func any(_ cols: [Int], count: Int) -> [Bool] {
            var mask = [Bool](repeating: false, count: count)
            for col in cols {
                for row in rows(col) { mask[Int(row)] = true }
            }
            return mask
        }

        init(_ entries: [[Int]], columns: Int) {
            var counts = [Int32](repeating: 0, count: columns + 1)
            for cols in entries { for col in cols { counts[col + 1] += 1 } }
            for col in 0..<columns { counts[col + 1] += counts[col] }
            var next = counts
            var out = [Int32](repeating: 0, count: Int(counts[columns]))
            for (row, cols) in entries.enumerated() {
                for col in cols {
                    out[Int(next[col])] = Int32(row)
                    next[col] += 1
                }
            }
            indptr = counts
            indices = out
        }
    }

    struct Settings: Sendable {
        let stop, negators, listGlue, filler, breaks: Set<String>
        let cues: [[String]]
        let reach, longest, ceiling: Int
        let pool, rrfK, depth: Int
        let recent, pop, words: Double
        let demote, priorDense, priorLex, loose, bm25Share, fuseBase, fuseSlope: Double
        let referenceWeight, referencePopular, wordsPop: Double
        let lexicalWeights, wordsWeights: String
        let lexicalTokenizer, wordsTokenizer, titleSeparator, tagGap: String
        let centralTiers: Set<Int>
    }

    let n: Int
    let dim: Int
    let settings: Settings

    let blob: Data
    let premiseOffset: Int
    let labelsOffset: Int
    let premiseScale: [Float]
    let labelScale: [Float]
    let labelRows: [Int32]
    let relationsIndptr: [Int32]
    let relationsIndices: [Int32]
    let titles: V4Titles

    let rank: [Double]
    let recency: [Float]
    let popular: [Float]
    let rating: [Int]
    let kind: [Int]
    let blocked, doujinshi, empty, explicit, placeholder, variant: [Bool]
    let isLabelled: [Bool]
    let dupGroup: [Int]
    let groups: [Int: [Int]]
    let has: Postings
    let central: Postings

    let tagNames: [String]
    let tagIdf: [Double]
    let sexual: Set<Int>
    let opposite: [Int: Int]
    let family: [Int: [Int]]
    let doujinshiCol: Int?

    let parseKeys: [String: [Int]]
    let typeWords: [String: [Int]]

    init(catalogue: V4Catalogue, tables: Data, metadata: [String: String], titles: V4Titles) throws
    {
        guard let search = metadata["search"].flatMap({ $0.data(using: .utf8) }),
            let meta = try JSONSerialization.jsonObject(with: search) as? [String: Any]
        else { throw ModelError.malformed("no search metadata") }

        n = try Self.value(meta, "N")
        dim = try Self.value(meta, "dim")
        settings = try Self.settings(meta)
        blob = tables
        self.titles = titles

        let entries = try Self.arrays(metadata)
        let premise = try Self.place("search_premise", 1, entries, tables)
        let labels = try Self.place("labels", 1, entries, tables)
        premiseOffset = premise.offset
        labelsOffset = labels.offset
        premiseScale = try Self.array("search_premise_scale", entries, tables)
        labelScale = try Self.array("labels_scale", entries, tables)
        labelRows = try Self.array("label_rows", entries, tables)
        relationsIndptr = try Self.array("relations_indptr", entries, tables)
        relationsIndices = try Self.array("relations_indices", entries, tables)
        guard premise.count == n * dim, labels.count == labelRows.count * dim,
            premiseScale.count == n, relationsIndptr.count == n + 1
        else {
            throw ModelError.sideFile(name: "tables.bin", reason: "search arrays do not match N")
        }

        let constants = meta["constants"] as? [String: Any] ?? [:]
        let types = meta["types"] as? [String] ?? []
        let ratings = meta["ratings"] as? [String] ?? []
        let medianYear = try Self.number(constants, "MEDIAN_YEAR")
        let yearSpan = try Self.number(constants, "YEAR_SPAN")
        let central = settings.centralTiers
        let logN = log1p(Double(n))

        let loaded = try catalogue.reader.read { db in
            var tags = (
                names: [String](), idf: [Double](), sexual: Set<Int>(), opposite: [Int: Int]()
            )
            var doujinshi: Int?
            for row in try Row.fetchAll(
                db, sql: "SELECT col, name, idf, sexual, opposite FROM tags ORDER BY col")
            {
                let col: Int = row[0]
                let name: String = row[1]
                tags.names.append(name)
                tags.idf.append(row[2] ?? 0)
                if (row[3] as Int?) ?? 0 != 0 { tags.sexual.insert(col) }
                if let other: Int = row[4] { tags.opposite[col] = other }
                if V3Text.normalise(name) == "doujinshi" { doujinshi = col }
            }
            var family: [Int: [Int]] = [:]
            for row in try Row.fetchAll(
                db, sql: "SELECT col, member FROM tag_families ORDER BY rowid")
            {
                family[row[0], default: []].append(row[1])
            }
            var parseKeys: [String: [Int]] = [:]
            for row in try Row.fetchAll(db, sql: "SELECT key, cols FROM parse_keys") {
                parseKeys[row[0]] = Self.ints(row[1])
            }
            var typeWords: [String: [Int]] = [:]
            for row in try Row.fetchAll(db, sql: "SELECT key, types FROM type_words") {
                typeWords[row[0]] = Self.ints(row[1])
            }

            var series = Series()
            let rows = try Row.fetchCursor(
                db,
                sql:
                    "SELECT rank, year, rating, type, flags, dup_group, tags FROM series ORDER BY row"
            )
            while let row = try rows.next() {
                let rank: Double = row[0] ?? 0
                series.rank.append(rank)
                let year: Double = row[1] ?? 0
                series.recency.append(
                    year > 0 ? Float(min(max((year - medianYear) / yearSpan, -1.5), 1.0)) : 0)
                series.popular.append(Float(1 - log1p(rank) / logN))
                series.rating.append(ratings.firstIndex(of: row[2] ?? "") ?? 0)
                series.kind.append(types.firstIndex(of: row[3] ?? "") ?? 0)
                let flags: Int = row[4] ?? 0
                series.flags.append(flags)
                series.dupGroup.append(row[5] ?? -1)
                var all = Set<Int>()
                var centralCols = Set<Int>()
                for entry in Self.entries(row[6] ?? Data()) {
                    all.insert(entry.col)
                    if central.contains(entry.tier) { centralCols.insert(entry.col) }
                }
                series.has.append(Array(all))
                series.central.append(Array(centralCols))
            }
            return (tags, doujinshi, family, parseKeys, typeWords, series)
        }

        let (tags, doujinshiCol, family, parseKeys, typeWords, series) = loaded
        guard series.rank.count == n else {
            throw ModelError.sideFile(name: "catalogue.sqlite", reason: "series do not match N")
        }
        tagNames = tags.names
        tagIdf = tags.idf
        sexual = tags.sexual
        opposite = tags.opposite
        self.doujinshiCol = doujinshiCol
        self.family = family
        self.parseKeys = parseKeys
        self.typeWords = typeWords

        rank = series.rank
        recency = series.recency
        popular = series.popular
        rating = series.rating
        kind = series.kind
        dupGroup = series.dupGroup
        blocked = series.flags.map { $0 & 1 != 0 }
        doujinshi = series.flags.map { $0 & 2 != 0 }
        empty = series.flags.map { $0 & 4 != 0 }
        explicit = series.flags.map { $0 & 8 != 0 }
        placeholder = series.flags.map { $0 & 16 != 0 }
        variant = series.flags.map { $0 & 32 != 0 }
        var groups: [Int: [Int]] = [:]
        for (row, group) in series.dupGroup.enumerated() where group >= 0 {
            groups[group, default: []].append(row)
        }
        self.groups = groups
        has = Postings(series.has, columns: tags.names.count)
        self.central = Postings(series.central, columns: tags.names.count)
        var labelled = [Bool](repeating: false, count: n)
        for row in labelRows { labelled[Int(row)] = true }
        isLabelled = labelled
    }

    private struct Series {
        var rank: [Double] = []
        var recency: [Float] = []
        var popular: [Float] = []
        var rating: [Int] = []
        var kind: [Int] = []
        var flags: [Int] = []
        var dupGroup: [Int] = []
        var has: [[Int]] = []
        var central: [[Int]] = []
    }

    static func arrays(_ metadata: [String: String]) throws -> [String: (offset: Int, count: Int)] {
        guard let arrays = metadata["arrays"].flatMap({ $0.data(using: .utf8) }),
            let index = try JSONSerialization.jsonObject(with: arrays) as? [[String: Any]]
        else { throw ModelError.malformed("no arrays metadata") }
        var entries: [String: (offset: Int, count: Int)] = [:]
        for entry in index {
            guard let name = entry["name"] as? String, let offset = entry["offset"] as? Int,
                let shape = entry["shape"] as? [Int]
            else { continue }
            entries[name] = (offset, shape.reduce(1, *))
        }
        return entries
    }

    static func place(
        _ name: String, _ size: Int, _ entries: [String: (offset: Int, count: Int)], _ tables: Data
    ) throws -> (offset: Int, count: Int) {
        guard let entry = entries[name], entry.offset + entry.count * size <= tables.count else {
            throw ModelError.sideFile(name: "tables.bin", reason: "no \(name)")
        }
        return entry
    }

    static func array<T>(
        _ name: String, _ entries: [String: (offset: Int, count: Int)], _ tables: Data
    )
        throws -> [T]
    {
        let entry = try place(name, MemoryLayout<T>.stride, entries, tables)
        return tables.withUnsafeBytes { raw in
            (0..<entry.count).map {
                raw.loadUnaligned(
                    fromByteOffset: entry.offset + $0 * MemoryLayout<T>.stride, as: T.self)
            }
        }
    }

    func relations(_ row: Int) -> ArraySlice<Int32> {
        relationsIndices[Int(relationsIndptr[row])..<Int(relationsIndptr[row + 1])]
    }

    static func entries(_ blob: Data) -> [(col: Int, tier: Int, spoiler: Bool)] {
        let bytes = [UInt8](blob)
        return stride(from: 0, to: bytes.count - bytes.count % 3, by: 3).map {
            i -> (col: Int, tier: Int, spoiler: Bool) in
            let flags = bytes[i + 2]
            let col = Int(bytes[i]) | Int(bytes[i + 1]) << 8
            return (col, Int(flags & 7), flags & 8 != 0)
        }
    }

    private static let token = try! NSRegularExpression(pattern: "[\\p{L}\\p{N}_']+|[.,;:!?/]")
    private static let word = try! NSRegularExpression(pattern: "^[\\p{L}\\p{N}_']+$")

    static func tokens(_ text: String) -> [String] {
        let normalised = V3Text.normalise(text).replacingOccurrences(of: "\u{2019}", with: "'")
        return token.matches(
            in: normalised, range: NSRange(normalised.startIndex..., in: normalised)
        )
        .compactMap { Range($0.range, in: normalised).map { String(normalised[$0]) } }
    }

    static func isWord(_ token: String) -> Bool {
        word.firstMatch(in: token, range: NSRange(token.startIndex..., in: token)) != nil
    }

    static func hash(_ text: String) -> Int64 {
        let (high, low) = V3Text.fnv1a64(text)
        return Int64(
            bitPattern: UInt64(UInt32(bitPattern: high)) << 32 | UInt64(UInt32(bitPattern: low)))
    }

    static func phrase(_ text: String) -> String {
        "\"" + text.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    private static func ints(_ text: String?) -> [Int] {
        (text ?? "").split(separator: ",").compactMap { Int($0) }
    }

    private static func value<T>(_ meta: [String: Any], _ key: String) throws -> T {
        guard let value = meta[key] as? T else {
            throw ModelError.malformed("search has no \(key)")
        }
        return value
    }

    private static func number(_ meta: [String: Any], _ key: String) throws -> Double {
        guard let value = meta[key] as? NSNumber else {
            throw ModelError.malformed("search has no \(key)")
        }
        return value.doubleValue
    }

    private static func settings(_ meta: [String: Any]) throws -> Settings {
        let words: [String: [String]] = try value(meta, "words")
        let constants: [String: Any] = try value(meta, "constants")
        let preset: [String: Any] = try value(meta, "preset")
        let fts: [String: Any] = try value(meta, "fts")
        let tiers: [String] = try value(meta, "tiers")
        let central: [String] = try value(meta, "central")
        let prose: [String: [NSNumber]] = try value(constants, "PROSE_WEIGHTS")
        let weights = { (name: String) in
            (prose[name] ?? []).map { "\($0.doubleValue)" }.joined(separator: ", ")
        }
        let set = { (name: String) in Set(words[name] ?? []) }
        return Settings(
            stop: set("STOP"), negators: set("NEGATORS"), listGlue: set("LIST_GLUE"),
            filler: set("FILLER"), breaks: set("BREAKS"),
            cues: try value(meta, "reference_cues"),
            reach: try value(meta, "negation_reach"),
            longest: try value(meta, "longest"),
            ceiling: try value(meta, "ceiling"),
            pool: try value(constants, "POOL"),
            rrfK: try value(constants, "RRF_K"),
            depth: try value(constants, "PROSE_DEPTH"),
            recent: try number(preset, "recent"),
            pop: try number(preset, "pop"),
            words: try number(preset, "words"),
            demote: try number(constants, "DEMOTE"),
            priorDense: try number(constants, "PRIOR_DENSE"),
            priorLex: try number(constants, "PRIOR_LEX"),
            loose: try number(constants, "LOOSE"),
            bm25Share: try number(constants, "BM25_SHARE"),
            fuseBase: try number(constants, "FUSE_BASE"),
            fuseSlope: try number(constants, "FUSE_SLOPE"),
            referenceWeight: try number(constants, "REFERENCE_WEIGHT"),
            referencePopular: try number(constants, "REFERENCE_POPULAR"),
            wordsPop: try number(constants, "WORDS_POP"),
            lexicalWeights: weights("lexical"),
            wordsWeights: weights("words"),
            lexicalTokenizer: try value(fts, "lexical"),
            wordsTokenizer: try value(fts, "words"),
            titleSeparator: try value(fts, "title_separator"),
            tagGap: try value(constants, "TAG_GAP"),
            centralTiers: Set(central.compactMap { tiers.firstIndex(of: $0) }))
    }
}

struct V4Titles: Sendable {
    let hashes: [Int64]
    let rows: [Int32]

    init(tables: Data, metadata: [String: String]) throws {
        let entries = try V4SearchData.arrays(metadata)
        hashes = try V4SearchData.array("title_hashes", entries, tables)
        rows = try V4SearchData.array("title_rows", entries, tables)
    }

    func row(_ key: String) -> Int? {
        let hash = V4SearchData.hash(key)
        var low = 0
        var high = hashes.count
        while low < high {
            let mid = (low + high) / 2
            if hashes[mid] < hash { low = mid + 1 } else { high = mid }
        }
        return low < hashes.count && hashes[low] == hash ? Int(rows[low]) : nil
    }

    func row(title: String) -> Int? {
        let key = V4SearchData.tokens(title).joined(separator: " ")
        return key.count >= 4 ? row(key) : nil
    }
}

extension V4SearchData {
    static let lexical = "lexical.sqlite"
    static let words = "words.sqlite"

    func buildIndexes(
        from catalogue: V4Catalogue, into folder: URL, progress: @Sendable (Double) -> Void
    )
        throws
    {
        let paths = [Self.lexical, Self.words].map { folder.appending(path: $0) }
        guard
            !paths.allSatisfy({
                FileManager.default.fileExists(atPath: $0.path(percentEncoded: false))
            })
        else { return }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let temporary = paths.map { $0.appendingPathExtension("tmp") }
        for url in temporary + paths { try? FileManager.default.removeItem(at: url) }

        let queues = try temporary.map { try DatabaseQueue(path: $0.path(percentEncoded: false)) }
        let gap = " \(settings.tagGap) "
        try queues[0].inDatabase { lexical in
            try queues[1].inDatabase { words in
                let pairs = [
                    (lexical, settings.lexicalTokenizer), (words, settings.wordsTokenizer),
                ]
                var inserts: [Statement] = []
                for (db, tokenizer) in pairs {
                    try db.execute(sql: "PRAGMA journal_mode = OFF; PRAGMA synchronous = OFF")
                    try db.execute(
                        sql: """
                            CREATE VIRTUAL TABLE docs USING fts5(title, tags, premise, synopsis, \
                            content = '', tokenize = '\(tokenizer)')
                            """)
                    try db.execute(sql: "BEGIN")
                    inserts.append(
                        try db.makeStatement(
                            sql:
                                "INSERT INTO docs(rowid, title, tags, premise, synopsis) VALUES (?, ?, ?, ?, ?)"
                        ))
                }
                try catalogue.reader.read { source in
                    let rows = try Row.fetchCursor(
                        source,
                        sql:
                            "SELECT row, original_title, alt_titles, tags, premise, synopsis FROM series ORDER BY row"
                    )
                    var done = 0
                    while let row = try rows.next() {
                        let alts = V3Display.SeriesRow.list(row[2])
                        let title = ([row[1] ?? ""] + alts).joined(
                            separator: settings.titleSeparator)
                        let tags = Self.entries(row[3] ?? Data()).flatMap { entry in
                            Array(
                                repeating: tagNames[entry.col],
                                count: settings.centralTiers.contains(entry.tier) ? 2 : 1)
                        }.joined(separator: gap)
                        let premise: String = row[4] ?? ""
                        let synopsis: String = row[5] ?? ""
                        let id: Int = row[0]
                        for insert in inserts {
                            try insert.execute(arguments: [id + 1, title, tags, premise, synopsis])
                        }
                        done += 1
                        if done % 5000 == 0 { progress(Double(done) / Double(n)) }
                    }
                }
                for (db, _) in pairs {
                    try db.execute(sql: "COMMIT")
                    try db.execute(sql: "INSERT INTO docs(docs) VALUES ('optimize')")
                }
            }
        }
        for queue in queues { try queue.close() }
        for (from, to) in zip(temporary, paths) {
            try FileManager.default.moveItem(at: from, to: to)
        }
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var folder = folder
        try folder.setResourceValues(values)
    }
}
