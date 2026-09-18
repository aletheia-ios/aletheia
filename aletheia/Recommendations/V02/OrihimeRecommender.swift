//
//  OrihimeRecommender.swift
//  aletheia
//
//  Created by Angelo Carasig on 21/8/2026.
//

import CoreGraphics
import Foundation
import ImageIO
import Tagged

actor OrihimeRecommender: RecommenderService {
    private struct Loaded {
        let bundle: OrihimeBundle
        let rails: OrihimeRails
        let aliasIndex: OrihimeAliasIndex
        let tagVocabulary: OrihimeTagVocabulary
        let display: OrihimeDisplay?
        let scorer: OrihimeScorer?
        let relations: OrihimeRelations?
        let coverProjection: OrihimeCoverProjection?
        let textEncoder: OrihimeTextEncoder
        let coverEncoder: OrihimeCoverEncoder
    }

    private var loaded: Loaded?
    private var failure: RecommenderError?
    private let source: OrihimeBundle.Source

    init(source: OrihimeBundle.Source) {
        self.source = source
    }

    var descriptor: RecommenderDescriptor {
        get async {
            guard let state = try? state() else {
                return RecommenderDescriptor(
                    slug: "orihime", name: "Content v02",
                    formatVersion: 0, titleCount: 0,
                    encodesText: true, hasMetadata: false)
            }
            return RecommenderDescriptor(
                slug: "orihime",
                name: "Content v02",
                formatVersion: state.bundle.manifest.packSchema,
                titleCount: state.bundle.manifest.corpus.titles,
                encodesText: true,
                hasMetadata: state.display != nil)
        }
    }

    func prepare() async throws {
        let state = try state()
        guard state.scorer != nil, state.relations != nil, state.coverProjection != nil else {
            throw RecommenderError.malformed(
                file: "bundle", reason: "live data missing")
        }
        try await state.textEncoder.prepare(bundle: state.bundle)
        try await state.coverEncoder.prepare(bundle: state.bundle)
    }

    func warm() async {
        _ = try? state()
    }

    func recommend(
        _ payload: Payload,
        ceiling: ContentCeiling,
        formats: Set<CatalogFormat>,
        limit: Int
    ) async throws -> RecommendationSet {
        let state = try state()
        let seed = resolve(payload, in: state)

        guard let row = seed.row else {
            return await projected(payload, in: state, ceiling: ceiling, formats: formats, limit: limit)
        }
        let seedCatalogId = catalogID(forRow: row, in: state)

        guard
            let candidates = state.rails.candidates(
                forRow: row, ceiling: ceiling, formats: formats, limit: limit)
        else {
            return liveScore(row: row, seed: seed, seedCatalogId: seedCatalogId, in: state,
                ceiling: ceiling, formats: formats, limit: limit)
        }

        let results = candidates.compactMap { present($0, in: state) }
        return RecommendationSet(
            seed: seed, seedCatalogId: seedCatalogId, wTagEff: 1, used: 1, results: results)
    }

    // MARK: live compute

    private func projected(
        _ payload: Payload, in state: Loaded, ceiling: ContentCeiling, formats: Set<CatalogFormat>,
        limit: Int
    ) async -> RecommendationSet {
        let matchedColumns = state.tagVocabulary.columns(forNames: payload.tags)
        let seed = Seed.projected(
            encoded: matchedColumns.count, dropped: max(0, payload.tags.count - matchedColumns.count))

        guard let scorer = state.scorer else {
            return RecommendationSet(seed: seed, seedCatalogId: nil, wTagEff: 0, used: 0, results: [])
        }

        var virtualSeed = OrihimeVirtualSeed()
        virtualSeed.title = payload.titles.first ?? ""
        virtualSeed.synopsis = payload.synopsis
        virtualSeed.tagNames = payload.tags
        virtualSeed.year = payload.year

        var synopsisEmbedding: [Float]?
        let trimmedSynopsis = payload.synopsis.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedSynopsis.isEmpty {
            do {
                try await state.textEncoder.prepare(bundle: state.bundle)
                let raw = try await state.textEncoder.encode(trimmedSynopsis)
                synopsisEmbedding = scorer.synopsisVector(fromRawEmbedding: raw)
            } catch {
                AppLog.shared.log(
                    "orihime live-compute text encode failed - \(error)",
                    level: .error, category: .recommendations)
            }
        }

        var coverEmbedding: [Float]?
        if let coverURL = payload.cover, let coverProjection = state.coverProjection,
            let cgImage = Self.decodeCover(coverURL)
        {
            do {
                try await state.coverEncoder.prepare(bundle: state.bundle)
                let raw = try await state.coverEncoder.encode(cgImage)
                coverEmbedding = try coverProjection.project(raw)
            } catch {
                AppLog.shared.log(
                    "orihime live-compute cover encode failed - \(error)",
                    level: .error, category: .recommendations)
            }
        }

        guard synopsisEmbedding != nil || coverEmbedding != nil || !matchedColumns.isEmpty else {
            AppLog.shared.log(
                "orihime live-compute refused (thin seed) - synopsis \(payload.synopsis.count) chars, cover \(payload.cover != nil ? "present" : "absent"), \(matchedColumns.count)/\(payload.tags.count) tags matched",
                level: .debug, category: .recommendations)
            return RecommendationSet(seed: seed, seedCatalogId: nil, wTagEff: 0, used: 0, results: [])
        }

        let result = scorer.score(
            seed: virtualSeed, synopsisEmbedding: synopsisEmbedding, coverEmbedding: coverEmbedding,
            ceiling: ceiling, formats: formats, limit: limit)

        let candidates = result.scored.map {
            OrihimeCandidate(
                row: $0.row, catalogId: state.rails.catalogId(forRow: $0.row), score: Float($0.score))
        }
        let results = candidates.compactMap { present($0, in: state) }
        if result.scored.count != results.count {
            AppLog.shared.log(
                "orihime projected() - present() dropped \(result.scored.count - results.count) of \(result.scored.count) scored candidates",
                level: .error, category: .recommendations)
        }

        AppLog.shared.log(
            "orihime live-compute - synopsis \(synopsisEmbedding != nil), cover \(coverEmbedding != nil), \(matchedColumns.count)/\(payload.tags.count) tags, used \(String(format: "%.2f", result.used)), \(results.count) results",
            level: .debug, category: .recommendations)

        return RecommendationSet(
            seed: seed, seedCatalogId: nil, wTagEff: Float(result.tagGate), used: Float(result.used),
            results: results)
    }

    private func liveScore(
        row: Int, seed: Seed, seedCatalogId: CatalogID?, in state: Loaded,
        ceiling: ContentCeiling, formats: Set<CatalogFormat>, limit: Int
    ) -> RecommendationSet {
        guard let scorer = state.scorer, let relations = state.relations else {
            return RecommendationSet(
                seed: seed, seedCatalogId: seedCatalogId, wTagEff: 0, used: 0, results: [])
        }

        let result = scorer.score(
            seedRow: row, relatedRows: relations.rows(relatedTo: row),
            ceiling: ceiling, formats: formats, limit: limit)

        let candidates = result.scored.map {
            OrihimeCandidate(
                row: $0.row, catalogId: state.rails.catalogId(forRow: $0.row), score: Float($0.score))
        }
        let results = candidates.compactMap { present($0, in: state) }

        AppLog.shared.log(
            "orihime live-compute (resolved row \(row)) - used \(String(format: "%.2f", result.used)), \(results.count) results",
            level: .debug, category: .recommendations)

        return RecommendationSet(
            seed: seed, seedCatalogId: seedCatalogId, wTagEff: Float(result.tagGate),
            used: Float(result.used), results: results)
    }

    private static func decodeCover(_ url: URL) -> CGImage? {
        guard let data = try? Data(contentsOf: url),
            let source = CGImageSourceCreateWithData(data as CFData, nil)
        else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    // MARK: resolution

    private func resolve(_ payload: Payload, in state: Loaded) -> Seed {
        if let id = payload.catalogId,
            let row = state.rails.row(forCatalogId: Int64(id.rawValue))
        {
            return .linked(id, row: row)
        }
        let votes = state.aliasIndex.tally(for: payload.titles)
        if let best = votes.max(by: { ($0.value, $1.key) < ($1.value, $0.key) }) {
            let matched = payload.titles.first {
                state.aliasIndex.candidates(for: $0).contains(best.key)
            }
            return .resolved(row: best.key, matched: matched ?? "", votes: best.value)
        }
        return .projected(encoded: 0, dropped: payload.tags.count)
    }

    private func catalogID(forRow row: Int, in state: Loaded) -> CatalogID? {
        Int32(exactly: state.rails.catalogId(forRow: row)).map(CatalogID.init(rawValue:))
    }

    // MARK: presentation

    private func present(_ candidate: OrihimeCandidate, in state: Loaded) -> Recommendation? {
        guard let catalogId = Int32(exactly: candidate.catalogId).map(CatalogID.init(rawValue:))
        else { return nil }
        let row = candidate.row

        return Recommendation(
            catalogId: catalogId,
            row: row,
            title: state.display?.title(row) ?? "",
            authors: state.display?.authors(row) ?? [],
            artists: state.display?.artists(row) ?? [],
            cover: state.display?.cover(row),
            synopsis: state.display?.synopsis(row),
            tags: state.tagVocabulary.names(forRow: row),
            classification: state.rails.classification(forRow: row),
            publication: state.display?.status(row).publication ?? .Unknown,
            year: state.rails.year(forRow: row),
            format: state.rails.format(forRow: row) ?? .other,
            register: state.rails.register(forRow: row),
            score: candidate.score,
            confidence: 0,
            blocks: .init(tag: 0, embedding: 0, era: 0))
    }

    // MARK: loading

    private func state() throws -> Loaded {
        if let loaded { return loaded }
        if let failure { throw failure }
        do {
            let bundle = try OrihimeBundle.load(from: source)
            let rails = try OrihimeRails(bundle: bundle)
            let tagVocabulary = try OrihimeTagVocabulary(bundle: bundle)

            var scorer: OrihimeScorer?
            do {
                scorer = try OrihimeScorer(bundle: bundle, rails: rails, tagVocabulary: tagVocabulary)
            } catch {
                AppLog.shared.log(
                    "orihime scorer unavailable, live compute disabled - \(error)",
                    level: .error, category: .recommendations)
            }
            var coverProjection: OrihimeCoverProjection?
            do {
                coverProjection = try OrihimeCoverProjection(bundle: bundle)
            } catch {
                AppLog.shared.log(
                    "orihime cover projection unavailable - \(error)", level: .error, category: .recommendations)
            }
            var relations: OrihimeRelations?
            do {
                relations = try OrihimeRelations(bundle: bundle)
            } catch {
                AppLog.shared.log(
                    "orihime relations unavailable - \(error)", level: .error, category: .recommendations)
            }

            let state = Loaded(
                bundle: bundle,
                rails: rails,
                aliasIndex: try OrihimeAliasIndex(bundle: bundle),
                tagVocabulary: tagVocabulary,
                display: OrihimeDisplay(bundle: bundle),
                scorer: scorer,
                relations: relations,
                coverProjection: coverProjection,
                textEncoder: OrihimeTextEncoder(),
                coverEncoder: OrihimeCoverEncoder())
            loaded = state
            return state
        } catch let error as RecommenderError {
            failure = error
            throw error
        } catch {
            let wrapped = RecommenderError.malformed(
                file: "bundle", reason: String(describing: error))
            failure = wrapped
            throw wrapped
        }
    }
}
