//
//  V4Pack.swift
//  Aletheia
//
//  Created by Angelo Carasig on 18/10/2026.
//

import Accelerate
import CoreML
import Foundation
import SentencepieceTokenizer
import os

actor V4Pack: RecommenderPack {
    static let contract = "aletheia.recommender/4"
    static let required = ["catalogue.sqlite", "sentencepiece.bpe.model", "tables.bin"]
    private static let chunk = 4096
    private static let themedMinimum = 6
    private static let neighbours = 60
    private static let batch = 8
    private static let lanes = 2
    private static let railsFile = "picked-rails.json"

    private let name: String
    private let locate: @Sendable () throws -> URL
    private let cache: @Sendable () throws -> URL

    private var loaded: Loaded?
    private var loading: Task<Loaded, Error>?
    private var verified = false
    private var searcher: (search: V4Search, encode: MLModel)?

    private struct Loaded {
        let seed: MLModel
        let rank: MLModel
        let compiled: URL
        let constraint: MLImageConstraint
        let catalogue: V4Catalogue
        let tags: [String: V3Tag]
        let tokenizer: SentencepieceTokenizer
        let tables: Data
        let index: [Table]
        let titles: V4Titles
        let metadata: [String: String]
        let package: URL
        let side: URL
        let files: [String: V3Pack.SideFile]
        let label: String
    }

    private struct StoredRails: Codable {
        let build: String
        let rails: [Int: [Int32]]
    }

    struct Table: Decodable, Sendable {
        let name: String
        let rows: Int
        let width: Int
        let offset: Int
        let scaleOffset: Int

        enum CodingKeys: String, CodingKey {
            case name, rows, width, offset
            case scaleOffset = "scale_offset"
        }
    }

    init(
        name: String,
        package locate: @escaping @Sendable () throws -> URL,
        cache: @escaping @Sendable () throws -> URL
    ) {
        self.name = name
        self.locate = locate
        self.cache = cache
    }

    init(option: RecommendationModelOption) {
        self.init(
            name: option.name, package: { try option.packageURL() },
            cache: { try option.directory() })
    }

    func prepare(verifying: Bool) async throws {
        let loaded = try await load()
        guard verifying, !verified else { return }
        try V3Pack.verify(loaded.files, in: loaded.side)
        verified = true
    }

    func recommend(_ seed: V3Seed, ceiling: Int32, limit: Int) async throws -> [Recommendation] {
        let loaded = try await load()
        let prediction = try await predict(seed, ceiling: ceiling)
        return try loaded.catalogue.recommendations(for: Array(prediction.ids.prefix(limit)))
    }

    func similar(_ seed: V3Seed, ceiling: Int32, limit: Int, library: [LibrarySeries]) async throws
        -> SimilarTitles
    {
        let loaded = try await load()
        let (prediction, row) = try await run(seed, ceiling: ceiling)
        let main = try loaded.catalogue.recommendations(for: Array(prediction.ids.prefix(limit)))
        guard row >= 0 else { return SimilarTitles(main: main, themed: []) }

        let rails = try loaded.catalogue.themedRails(row: Int(row))
        let excluded = Set(try rows(library, loaded).compactMap { $0 })
        let cards = try loaded.catalogue.series(
            rows: Array(Set(rails.flatMap(\.picks) + [Int(row)])))
        let allowed = max(Int(ceiling), cards[Int(row)]?.ratingIndex ?? 0)
        let themed = rails.compactMap { rail -> ThemedRail? in
            let picks = rail.picks.filter { !excluded.contains($0) }.compactMap { cards[$0] }
                .filter { $0.ratingIndex <= allowed }.map(loaded.catalogue.card)
            return picks.count >= Self.themedMinimum
                ? ThemedRail(name: rail.name, picks: picks) : nil
        }
        return SimilarTitles(main: main, themed: themed)
    }

    func picked(_ library: [LibrarySeries], now: Date) async throws -> [Recommendation] {
        let loaded = try await load()
        guard let json = loaded.metadata["history"]?.data(using: .utf8) else {
            throw ModelError.malformed("no history metadata")
        }
        let settings = try JSONDecoder().decode(V4History.Settings.self, from: json)
        let all = zip(library, try rows(library, loaded)).compactMap { series, row in
            row.map {
                V4History.Series(
                    row: $0, added: Int64(series.added.timeIntervalSince1970),
                    reads: series.reads.map { Int64($0.timeIntervalSince1970) },
                    hidden: series.hidden)
            }
        }
        let started = Date.now
        let history = V4History(settings: settings)
        let t = Int64(now.timeIntervalSince1970)
        let seeds = history.seeds(all, at: t)
        let build = loaded.compiled.lastPathComponent
        var stored = storedRails(build: build)
        let missing = seeds.subtracting(stored.keys).sorted()

        for start in stride(from: 0, to: missing.count, by: Self.batch) {
            try Task.checkCancellation()
            let group = Array(missing[start..<min(start + Self.batch, missing.count)])
            let scores = try Self.products(
                matchedRows: group, tables: loaded.tables, index: loaded.index)
            let pairs = Array(zip(group, scores))

            for lane in stride(from: 0, to: pairs.count, by: Self.lanes) {
                try await withThrowingTaskGroup(of: (Int, [Int32]).self) { tasks in
                    for (row, score) in pairs[lane..<min(lane + Self.lanes, pairs.count)] {
                        tasks.addTask {
                            let ids = try await self.rail(
                                row: row, scores: score, sameType: true, ceiling: settings.ceiling,
                                k: settings.k, loaded)
                            return (row, ids)
                        }
                    }

                    for try await (row, ids) in tasks { stored[row] = ids }
                }
            }

            store(stored, build: build)
        }

        let ids = stored.filter { seeds.contains($0.key) }
        let rowOf = try loaded.catalogue.rows(ids: Array(Set(ids.values.joined().map(Int64.init))))
        let rails = ids.mapValues { $0.compactMap { rowOf[Int64($0)] } }
        let cards = try loaded.catalogue.series(rows: Array(Set(rails.values.joined())))
        let creators = cards.mapValues {
            Set(V3Display.SeriesRow.list($0.creators).map(V3Text.normalise).filter { !$0.isEmpty })
        }
        let picked = history.rail(all, at: t, rails: rails, creators: creators)
        AppLog.shared.log(
            "\(loaded.label) picked \(picked.count) from \(rails.count) rails, \(missing.count) built (\(all.count) of \(library.count) series in the catalogue) in \(Int(Date.now.timeIntervalSince(started) * 1000))ms",
            category: .recommendations)
        return picked.compactMap { cards[$0] }.map(loaded.catalogue.card)
    }

    func cards(_ ids: [Int32]) async throws -> [Recommendation] {
        try await load().catalogue.recommendations(for: ids)
    }

    func matched(_ library: [LibrarySeries]) async throws -> [Recommendation?] {
        let loaded = try await load()
        let rows = try rows(library, loaded)
        let found = try loaded.catalogue.series(rows: rows.compactMap { $0 })
        return rows.map { $0.flatMap { found[$0] }.map(loaded.catalogue.card) }
    }

    func owned(_ library: [LibrarySeries]) async throws -> Set<Int32> {
        Set(try await matched(library.filter(\.inLibrary)).compactMap { $0?.id })
    }

    func prepareSearch(progress: @escaping @Sendable (Double) -> Void) async throws {
        guard searcher == nil else { return }
        let loaded = try await load()
        let started = Date.now
        let folder = loaded.package.deletingLastPathComponent().appending(
            path: "search", directoryHint: .isDirectory)
        let data = try V4SearchData(
            catalogue: loaded.catalogue, tables: loaded.tables, metadata: loaded.metadata,
            titles: loaded.titles)
        try data.buildIndexes(from: loaded.catalogue, into: folder, progress: progress)
        let search = try V4Search(data: data, folder: folder)
        let encode = try await Self.function("encode", compiled: loaded.compiled)
        searcher = (search, encode)
        AppLog.shared.log(
            "\(loaded.label) search ready in \(Int(Date.now.timeIntervalSince(started) * 1000))ms",
            category: .recommendations)
    }

    func search(_ text: String, library: [LibrarySeries], limit: Int) async throws -> [StoryResult]
    {
        try await prepareSearch { _ in }
        let loaded = try await load()
        guard let (search, encode) = searcher else { throw ModelError.unavailable }
        let started = Date.now

        let (ids, mask) = try V3Inputs.tokens("query: " + search.denseText(text), loaded.tokenizer)
        let shape = [1, NSNumber(value: ids.count)]
        let textIds = try MLMultiArray(shape: shape, dataType: .int32)
        let textMask = try MLMultiArray(shape: shape, dataType: .int32)
        for i in ids.indices {
            textIds[i] = NSNumber(value: ids[i])
            textMask[i] = NSNumber(value: mask[i])
        }
        let encoded = try await encode.prediction(
            from: MLDictionaryFeatureProvider(dictionary: [
                "text_ids": textIds, "text_mask": textMask,
            ]))
        guard let vector = encoded.featureValue(for: "embedding")?.multiArrayValue else {
            throw ModelError.malformed("encode has no embedding")
        }
        let embedding = (0..<vector.count).map { vector[$0].floatValue }

        var neighbours: [Int]?
        if let reference = search.reference(text) {
            let near = try await rail(
                row: reference.row, sameType: false, ceiling: Int32(search.data.settings.ceiling),
                k: Self.neighbours, loaded)
            let rowOf = try loaded.catalogue.rows(ids: near.map(Int64.init))
            neighbours = near.compactMap { rowOf[Int64($0)] }
        }
        let found = try search.run(text, embedding: embedding, neighbours: neighbours, k: limit)
        let owned = Set(try rows(library.filter(\.inLibrary), loaded).compactMap { $0 })
        let cards = try loaded.catalogue.series(rows: found)
        AppLog.shared.log(
            "\(loaded.label) search found \(found.count) in \(Int(Date.now.timeIntervalSince(started) * 1000))ms",
            level: .debug, category: .recommendations)
        return found.compactMap { cards[$0] }.map {
            StoryResult(
                recommendation: loaded.catalogue.card($0), inLibrary: owned.contains($0.row))
        }
    }

    private func rows(_ library: [LibrarySeries], _ loaded: Loaded) throws -> [Int?] {
        let byId = try loaded.catalogue.rows(ids: library.compactMap(\.mangaBaka))
        return library.map { series in
            series.mangaBaka.flatMap { byId[$0] }
                ?? series.titles.lazy.compactMap(loaded.titles.row(title:)).first
        }
    }

    private func rail(row: Int, sameType: Bool, ceiling: Int32, k: Int, _ loaded: Loaded)
        async throws
        -> [Int32]
    {
        let scores = try Self.products(
            matchedRows: [row], tables: loaded.tables, index: loaded.index)
        return try await rail(
            row: row, scores: scores[0], sameType: sameType, ceiling: ceiling, k: k, loaded)
    }

    private func rail(
        row: Int, scores: MLMultiArray, sameType: Bool, ceiling: Int32, k: Int, _ loaded: Loaded
    ) async throws -> [Int32] {
        var features: [String: MLFeatureValue] = [:]
        for (name, description) in loaded.rank.modelDescription.inputDescriptionsByName
        where !description.isOptional {
            guard let constraint = description.multiArrayConstraint else { continue }
            let array = try MLMultiArray(shape: constraint.shape, dataType: constraint.dataType)
            array.withUnsafeMutableBytes { bytes, _ in
                _ = bytes.initializeMemory(as: UInt8.self, repeating: 0)
            }
            features[name] = MLFeatureValue(multiArray: array)
        }
        features["matched_row"] = try Self.scalar(Int32(row))
        features["same_type"] = try Self.scalar(sameType ? 1 : 0)
        features["ceiling"] = try Self.scalar(ceiling)
        features["block_scores"] = MLFeatureValue(multiArray: scores)
        let ranked = try await loaded.rank.prediction(
            from: MLDictionaryFeatureProvider(dictionary: features))
        guard let ids = ranked.featureValue(for: "catalog_ids")?.multiArrayValue else {
            throw ModelError.malformed("rank has no catalog_ids")
        }
        return (0..<min(k, ids.count)).map { ids[$0].int32Value }.filter { $0 >= 0 }
    }

    private func storedRails(build: String) -> [Int: [Int32]] {
        guard let url = try? cache().appending(path: Self.railsFile),
            let data = try? Data(contentsOf: url),
            let stored = try? JSONDecoder().decode(StoredRails.self, from: data),
            stored.build == build
        else { return [:] }
        return stored.rails
    }

    private func store(_ rails: [Int: [Int32]], build: String) {
        guard let url = try? cache().appending(path: Self.railsFile),
            let data = try? JSONEncoder().encode(StoredRails(build: build, rails: rails))
        else { return }
        try? data.write(to: url, options: .atomic)
    }

    static func products(matchedRows: [Int], tables: Data, index: [Table]) throws -> [MLMultiArray]
    {
        let count = index.first?.rows ?? 0
        let columns = matchedRows.count
        let scores = try matchedRows.map { _ in
            try MLMultiArray(
                shape: [NSNumber(value: index.count), NSNumber(value: count)], dataType: .float32)
        }
        let destinations = scores.map {
            $0.dataPointer.bindMemory(to: Float.self, capacity: index.count * count)
        }

        tables.withUnsafeBytes { bytes in
            let base = bytes.baseAddress!
            for (i, table) in index.enumerated() {
                let quantised = (base + table.offset).assumingMemoryBound(to: Int8.self)
                let scale = (base + table.scaleOffset).assumingMemoryBound(to: Float.self)
                let width = vDSP_Length(table.width)
                var vectors = [Float](repeating: 0, count: table.width * columns)
                var vector = [Float](repeating: 0, count: table.width)
                vectors.withUnsafeMutableBufferPointer { matrix in
                    for (column, row) in matchedRows.enumerated() {
                        vDSP_vflt8(quantised + row * table.width, 1, &vector, 1, width)
                        var factor = scale[row]
                        vDSP_vsmul(vector, 1, &factor, matrix.baseAddress! + column, columns, width)
                    }
                }

                var scratch = [Float](repeating: 0, count: chunk * table.width)
                var product = [Float](repeating: 0, count: chunk * columns)
                for start in stride(from: 0, to: count, by: chunk) {
                    let rows = min(chunk, count - start)
                    vDSP_vflt8(
                        quantised + start * table.width, 1, &scratch, 1,
                        vDSP_Length(rows * table.width))
                    vDSP_mmul(
                        scratch, 1, vectors, 1, &product, 1, vDSP_Length(rows),
                        vDSP_Length(columns),
                        width)
                    product.withUnsafeBufferPointer { result in
                        for column in 0..<columns {
                            vDSP_vmul(
                                result.baseAddress! + column, columns, scale + start, 1,
                                destinations[column] + i * count + start, 1, vDSP_Length(rows))
                        }
                    }
                }
            }
        }
        return scores
    }

    func predict(_ seed: V3Seed, ceiling: Int32) async throws -> V3Pack.Prediction {
        try await run(seed, ceiling: ceiling).prediction
    }

    private func run(_ seed: V3Seed, ceiling: Int32) async throws -> (
        prediction: V3Pack.Prediction, row: Int32
    ) {
        let loaded = try await load()
        let started = Date.now
        let inputs = try V3Inputs(
            seed, tags: loaded.tags, tokenizer: loaded.tokenizer,
            cover: seed.cover.flatMap(V3Pack.image), ceiling: ceiling)
        let provider = try inputs.provider(imageConstraint: loaded.constraint)
        let seeded = try await loaded.seed.prediction(from: provider)
        guard let row = seeded.featureValue(for: "matched_row")?.multiArrayValue,
            let matched = seeded.featureValue(for: "matched_id")?.multiArrayValue
        else { throw ModelError.malformed("seed has no matched_row or matched_id") }
        let matchedRow = row[0].int32Value

        var features: [String: MLFeatureValue] = [:]
        for name in provider.featureNames { features[name] = provider.featureValue(for: name) }
        features["same_type"] = try Self.scalar(1)
        features["matched_row"] = try Self.scalar(matchedRow)
        features["block_scores"] = MLFeatureValue(
            multiArray: try Self.products(
                matchedRow: Int(matchedRow), seed: seeded, tables: loaded.tables,
                index: loaded.index))
        if matchedRow < 0, let tone = seeded.featureValue(for: "seed_tone") {
            features["seed_tone"] = tone
        }
        let ranked = try await loaded.rank.prediction(
            from: MLDictionaryFeatureProvider(dictionary: features))
        guard let ids = ranked.featureValue(for: "catalog_ids")?.multiArrayValue else {
            throw ModelError.malformed("rank has no catalog_ids")
        }

        let prediction = V3Pack.Prediction(
            matched: matched[0].int32Value,
            ids: (0..<ids.count).map { ids[$0].int32Value }.filter { $0 >= 0 })
        let path = prediction.matched >= 0 ? "catalogue \(prediction.matched)" : "raw"
        AppLog.shared.log(
            "\(loaded.label) \(path) as \(seed.type.rawValue) in \(Int(Date.now.timeIntervalSince(started) * 1000))ms",
            level: .debug, category: .recommendations)
        return (prediction, matchedRow)
    }

    static func products(matchedRow: Int, seed: MLFeatureProvider, tables: Data, index: [Table])
        throws -> MLMultiArray
    {
        let count = index.first?.rows ?? 0
        let scores = try MLMultiArray(
            shape: [NSNumber(value: index.count), NSNumber(value: count)], dataType: .float32)
        let destination = scores.dataPointer.bindMemory(
            to: Float.self, capacity: index.count * count)
        var vectors: [[Float]] = []
        for table in index {
            if matchedRow >= 0 {
                vectors.append([])
            } else {
                guard let vector = seed.featureValue(for: "seed_\(table.name)")?.multiArrayValue,
                    vector.count == table.width
                else { throw ModelError.malformed("seed has no seed_\(table.name)") }
                vectors.append((0..<table.width).map { vector[$0].floatValue })
            }
        }

        tables.withUnsafeBytes { bytes in
            let base = bytes.baseAddress!
            for (i, table) in index.enumerated() {
                let quantised = (base + table.offset).assumingMemoryBound(to: Int8.self)
                let scale = (base + table.scaleOffset).assumingMemoryBound(to: Float.self)
                let width = vDSP_Length(table.width)
                var vector = vectors[i]
                if matchedRow >= 0 {
                    vector = [Float](repeating: 0, count: table.width)
                    vDSP_vflt8(quantised + matchedRow * table.width, 1, &vector, 1, width)
                    var factor = scale[matchedRow]
                    vDSP_vsmul(vector, 1, &factor, &vector, 1, width)
                }
                var scratch = [Float](repeating: 0, count: chunk * table.width)
                let row = destination + i * count
                for start in stride(from: 0, to: count, by: chunk) {
                    let rows = min(chunk, count - start)
                    vDSP_vflt8(
                        quantised + start * table.width, 1, &scratch, 1,
                        vDSP_Length(rows * table.width))
                    vDSP_mmul(scratch, 1, vector, 1, row + start, 1, vDSP_Length(rows), 1, width)
                }
                vDSP_vmul(row, 1, scale, 1, row, 1, vDSP_Length(count))
            }
        }
        return scores
    }

    private static func scalar(_ value: Int32) throws -> MLFeatureValue {
        let array = try MLMultiArray(shape: [1], dataType: .int32)
        array[0] = NSNumber(value: value)
        return MLFeatureValue(multiArray: array)
    }

    private func load() async throws -> Loaded {
        if let loaded { return loaded }
        if let loading { return try await loading.value }
        let task = Task { [name, locate, cache] in
            try await Self.open(name: name, package: locate(), cache: cache())
        }
        loading = task
        defer { loading = nil }
        let opened = try await task.value
        loaded = opened
        return opened
    }

    private static func open(name: String, package: URL, cache: URL) async throws -> Loaded {
        let started = Date.now
        let label = "\(name) \(package.deletingLastPathComponent().lastPathComponent)"
        AppLog.shared.log(
            "\(label) loading - \(Int64(os_proc_available_memory()).formatted(.byteCount(style: .memory))) free",
            category: .recommendations)
        let compiled = try await V3Pack.compiledModel(package, in: cache, label: label)
        let seed = try await function("seed", compiled: compiled)
        let rank = try await function("rank", compiled: compiled)

        let metadata =
            seed.modelDescription.metadata[.creatorDefinedKey] as? [String: String] ?? [:]
        guard metadata["contract"] == contract else {
            throw ModelError.unsupportedContract(found: metadata["contract"])
        }
        guard
            let constraint = seed.modelDescription.inputDescriptionsByName["image"]?.imageConstraint
        else { throw ModelError.malformed("no image input constraint") }
        let index: [Table]
        do {
            index = try JSONDecoder().decode(
                [Table].self, from: Data((metadata["tables"] ?? "").utf8))
        } catch {
            throw ModelError.malformed("tables is not valid json - \(error)")
        }

        let side = package.appending(path: "Data/aletheia")
        let files = try V3Pack.sideFiles(metadata["side_files"], in: side, required: required)
        let tables = try Data(
            contentsOf: side.appending(path: "tables.bin"), options: .alwaysMapped)
        for table in index
        where table.rows != index[0].rows || table.offset + table.rows * table.width > tables.count
            || table.scaleOffset + table.rows * MemoryLayout<Float>.size > tables.count
        {
            throw ModelError.sideFile(
                name: "tables.bin", reason: "\(table.name) does not match its index entry")
        }

        let catalogue = try V4Catalogue(url: side.appending(path: "catalogue.sqlite"))
        let tokenizer = try SentencepieceTokenizer(
            modelPath: side.appending(path: "sentencepiece.bpe.model").path(percentEncoded: false),
            tokenOffset: 0)
        AppLog.shared.log(
            "\(label) loaded in \(Int(Date.now.timeIntervalSince(started) * 1000))ms",
            category: .recommendations)

        return Loaded(
            seed: seed, rank: rank, compiled: compiled, constraint: constraint,
            catalogue: catalogue,
            tags: try catalogue.tags(), tokenizer: tokenizer, tables: tables, index: index,
            titles: try V4Titles(tables: tables, metadata: metadata), metadata: metadata,
            package: package, side: side, files: files, label: label)
    }

    private static func function(_ name: String, compiled: URL) async throws -> MLModel {
        let configuration = MLModelConfiguration()
        configuration.computeUnits = .cpuOnly
        configuration.functionName = name
        do {
            return try await MLModel.load(contentsOf: compiled, configuration: configuration)
        } catch {
            throw ModelError.load(error)
        }
    }
}
