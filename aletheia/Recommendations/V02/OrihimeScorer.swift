//
//  OrihimeScorer.swift
//  aletheia
//
//  Created by Angelo Carasig on 21/8/2026.
//

import Accelerate
import Foundation

struct OrihimeScorer: Sendable {
    struct Scored: Sendable {
        let row: Int
        let score: Double
    }

    struct Result: Sendable {
        let scored: [Scored]
        let tagGate: Double
        let used: Double
    }

    private static let synopsisDim = 384
    private static let coverDim = 128

    private let rails: OrihimeRails
    private let tagVocabulary: OrihimeTagVocabulary
    private let eraTrend: OrihimeEraTrend
    private let popularity: OrihimePopularity
    private let blend: OrihimeBlendSpec

    private let synopsisVectors: MappedArray<Int8>
    private let synopsisScale: Float
    private let synopsisGate: [Double]
    private let synopsisMean: [Float]

    private let coverVectors: MappedArray<Int8>
    private let coverScale: Float
    private let coverGate: [Double]

    private let eraGate: [Double]
    private let tagCandidateGate: [Double]

    private let titleCount: Int

    init(
        bundle: OrihimeBundle, rails: OrihimeRails, tagVocabulary: OrihimeTagVocabulary
    ) throws {
        self.rails = rails
        self.tagVocabulary = tagVocabulary
        eraTrend = try OrihimeEraTrend(bundle: bundle)
        popularity = try OrihimePopularity(bundle: bundle)
        blend = try OrihimeBlendSpec.load(bundle: bundle)

        titleCount = rails.titleCount

        synopsisVectors = try bundle.array("vectors/synopsis.npy", of: Int8.self)
        synopsisScale = try Self.scalar(bundle, "vectors/synopsis-scale.npy")
        let synopsisGateRaw = try bundle.array("vectors/synopsis_gate.npy", of: Float16.self)
        synopsisGate = synopsisGateRaw.withUnsafeBufferPointer { values in
            (0..<values.count).map { Double(values[$0]) }
        }
        let meanRaw = try bundle.array("params/text-synopsis-mean.npy", of: Float.self)
        synopsisMean = meanRaw.withUnsafeBufferPointer { Array($0) }

        let cover = try bundle.array("vectors/cover.npy", of: Int8.self)
        coverVectors = cover
        coverScale = try Self.scalar(bundle, "vectors/cover-scale.npy")
        coverGate = Self.coverGate(cover, titleCount: titleCount, dim: Self.coverDim)

        eraGate = Self.eraGate(rails, titleCount: titleCount)

        let tagFull = blend.block("tags")?.param("tag_count_full", 12) ?? 12
        tagCandidateGate = tagVocabulary.candidateGate(full: tagFull)
    }

    private static func coverGate(_ vectors: MappedArray<Int8>, titleCount: Int, dim: Int) -> [Double]
    {
        var gate = [Double](repeating: 0, count: titleCount)
        vectors.withUnsafeBufferPointer { values in
            for row in 0..<titleCount {
                let base = row * dim
                for d in 0..<dim where values[base + d] != 0 {
                    gate[row] = 1
                    break
                }
            }
        }
        return gate
    }

    private static func eraGate(_ rails: OrihimeRails, titleCount: Int) -> [Double] {
        var gate = [Double](repeating: 0, count: titleCount)
        rails.withYears { years in
            for row in 0..<titleCount where years[row] != OrihimeRails.yearUnknownRaw {
                gate[row] = 1
            }
        }
        return gate
    }

    private static func scalar(_ bundle: OrihimeBundle, _ file: String) throws -> Float {
        let array = try bundle.array(file, of: Float.self)
        guard array.count == 1 else {
            throw RecommenderError.malformed(file: file, reason: "expected a single scale value")
        }
        return array[0]
    }

    func synopsisVector(fromRawEmbedding raw: [Float]) -> [Float] {
        var centred = [Float](repeating: 0, count: raw.count)
        vDSP_vsub(synopsisMean, 1, raw, 1, &centred, 1, vDSP_Length(raw.count))
        var norm: Float = 0
        vDSP_svesq(centred, 1, &norm, vDSP_Length(centred.count))
        norm = norm.squareRoot()
        guard norm > 0 else { return centred }
        var unit = [Float](repeating: 0, count: centred.count)
        var divisor = norm
        vDSP_vsdiv(centred, 1, &divisor, &unit, 1, vDSP_Length(centred.count))
        return unit
    }

    func score(
        seed: OrihimeVirtualSeed,
        synopsisEmbedding: [Float]?,
        coverEmbedding: [Float]?,
        ceiling: ContentCeiling,
        formats: Set<CatalogFormat>,
        limit: Int
    ) -> Result {
        let candidateMask = rails.candidateMask(ceiling: ceiling, formats: formats, register: seed.register)
        let candidateRows = (0..<titleCount).filter { candidateMask[$0] }
        guard !candidateRows.isEmpty else {
            AppLog.shared.log(
                "orihime scorer.score() - 0 candidate rows (ceiling \(ceiling), register \(seed.register))",
                level: .error, category: .recommendations)
            return Result(scored: [], tagGate: 0, used: 0)
        }

        var total = [Double](repeating: 0, count: titleCount)
        var weightSum = 0.0
        var tagGate = 0.0
        let totalWeight =
            ["tags", "synopsis", "era", "cover"].reduce(0.0) { $0 + (blend.block($1)?.weight ?? 0) }

        func contribute(similarity: [Double], candidateGate: [Double], seedGate: Double, weight: Double) {
            guard seedGate > 0, weight > 0 else { return }
            let filled = softFill(similarity, gate: candidateGate)
            let z = zScore(filled, over: candidateRows)
            let effective = seedGate * weight
            for row in 0..<titleCount { total[row] += effective * z[row] }
            weightSum += effective
        }

        if let spec = blend.block("tags") {
            let full = spec.param("tag_count_full", 12)
            let columns = tagVocabulary.columns(forNames: seed.tagNames)
            let gate = tagVocabulary.gate(tagCount: columns.count, full: full)
            tagGate = gate
            if gate > 0 {
                let similarity = tagVocabulary.similarity(toColumns: columns)
                contribute(
                    similarity: similarity, candidateGate: tagCandidateGate, seedGate: gate,
                    weight: spec.weight)
            }
        }

        if let spec = blend.block("synopsis"), let synopsisEmbedding {
            let zeroChars = spec.param("zero_chars", 30)
            let fullChars = spec.param("full_chars", 240)
            let chars = seed.synopsis.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ").count
            let gate = min(
                max((Double(chars) - zeroChars) / max(fullChars - zeroChars, 1e-9), 0), 1)
            if gate > 0 {
                let similarity = denseSimilarity(
                    seed: synopsisEmbedding, vectors: synopsisVectors, scale: synopsisScale,
                    dim: Self.synopsisDim)
                contribute(
                    similarity: similarity, candidateGate: synopsisGate, seedGate: gate,
                    weight: spec.weight)
            }
        }

        if let spec = blend.block("era"), let seedYear = seed.year {
            let tau = spec.param("year_tau", 3.0)
            let waveGain = spec.param("wave_gain", 1.0)
            let topTags = Int(spec.param("trend_top_tags", 2))
            let trend = eraTrend.trend(forTagNames: seed.tagNames, top: topTags)
            let gain = 1.0 + waveGain * trend
            let similarity = eraSimilarity(seedYear: seedYear, tau: tau)
            contribute(
                similarity: similarity, candidateGate: eraGate, seedGate: 1.0,
                weight: spec.weight * gain)
        }

        if let spec = blend.block("cover"), let coverEmbedding {
            let similarity = denseSimilarity(
                seed: coverEmbedding, vectors: coverVectors, scale: coverScale, dim: Self.coverDim)
            contribute(
                similarity: similarity, candidateGate: coverGate, seedGate: 1.0, weight: spec.weight)
        }

        if weightSum > 0 {
            for row in 0..<titleCount { total[row] /= weightSum }
        }

        let popularityZ = zScore(popularity.percentile, over: candidateRows)
        for row in 0..<titleCount { total[row] += blend.popularityWeight * popularityZ[row] }

        let ranked = candidateRows.sorted { total[$0] > total[$1] }
        let scored = ranked.prefix(limit).map { Scored(row: $0, score: total[$0]) }
        let used = totalWeight > 0 ? weightSum / totalWeight : 0
        return Result(scored: Array(scored), tagGate: tagGate, used: used)
    }

    func score(
        seedRow: Int,
        relatedRows: [Int],
        ceiling: ContentCeiling,
        formats: Set<CatalogFormat>,
        limit: Int
    ) -> Result {
        let candidateMask = rails.candidateMask(
            forSeedRow: seedRow, ceiling: ceiling, formats: formats, relatedRows: relatedRows)
        let candidateRows = (0..<titleCount).filter { candidateMask[$0] }
        guard !candidateRows.isEmpty else { return Result(scored: [], tagGate: 0, used: 0) }

        var total = [Double](repeating: 0, count: titleCount)
        var weightSum = 0.0
        var tagGate = 0.0
        let totalWeight =
            ["tags", "synopsis", "era", "cover"].reduce(0.0) { $0 + (blend.block($1)?.weight ?? 0) }

        func contribute(similarity: [Double], candidateGate: [Double], seedGate: Double, weight: Double) {
            guard seedGate > 0, weight > 0 else { return }
            let filled = softFill(similarity, gate: candidateGate)
            let z = zScore(filled, over: candidateRows)
            let effective = seedGate * weight
            for row in 0..<titleCount { total[row] += effective * z[row] }
            weightSum += effective
        }

        if let spec = blend.block("tags") {
            let full = spec.param("tag_count_full", 12)
            let gate = tagVocabulary.gate(tagCount: tagVocabulary.tagCount(forRow: seedRow), full: full)
            tagGate = gate
            if gate > 0 {
                let similarity = tagVocabulary.similarity(toRow: seedRow)
                contribute(
                    similarity: similarity, candidateGate: tagCandidateGate, seedGate: gate,
                    weight: spec.weight)
            }
        }

        if let spec = blend.block("synopsis") {
            let gate = synopsisGate[seedRow]
            if gate > 0 {
                let seedVector = dequantizedRow(
                    synopsisVectors, row: seedRow, scale: synopsisScale, dim: Self.synopsisDim)
                let similarity = denseSimilarity(
                    seed: seedVector, vectors: synopsisVectors, scale: synopsisScale,
                    dim: Self.synopsisDim)
                contribute(
                    similarity: similarity, candidateGate: synopsisGate, seedGate: gate,
                    weight: spec.weight)
            }
        }

        if let spec = blend.block("era"), let seedYear = rails.year(forRow: seedRow) {
            let tau = spec.param("year_tau", 3.0)
            let waveGain = spec.param("wave_gain", 1.0)
            let topTags = Int(spec.param("trend_top_tags", 2))
            let trend = eraTrend.trend(forTagNames: tagVocabulary.names(forRow: seedRow), top: topTags)
            let gain = 1.0 + waveGain * trend
            let similarity = eraSimilarity(seedYear: seedYear, tau: tau)
            contribute(
                similarity: similarity, candidateGate: eraGate, seedGate: 1.0,
                weight: spec.weight * gain)
        }

        if let spec = blend.block("cover") {
            let gate = coverGate[seedRow]
            if gate > 0 {
                let seedVector = dequantizedRow(
                    coverVectors, row: seedRow, scale: coverScale, dim: Self.coverDim)
                let similarity = denseSimilarity(
                    seed: seedVector, vectors: coverVectors, scale: coverScale, dim: Self.coverDim)
                contribute(
                    similarity: similarity, candidateGate: coverGate, seedGate: gate,
                    weight: spec.weight)
            }
        }

        if weightSum > 0 {
            for row in 0..<titleCount { total[row] /= weightSum }
        }

        let popularityZ = zScore(popularity.percentile, over: candidateRows)
        for row in 0..<titleCount { total[row] += blend.popularityWeight * popularityZ[row] }

        let ranked = candidateRows.sorted { total[$0] > total[$1] }
        let scored = ranked.prefix(limit).map { Scored(row: $0, score: total[$0]) }
        let used = totalWeight > 0 ? weightSum / totalWeight : 0
        return Result(scored: Array(scored), tagGate: tagGate, used: used)
    }

    private func dequantizedRow(
        _ vectors: MappedArray<Int8>, row: Int, scale: Float, dim: Int
    ) -> [Float] {
        var result = [Float](repeating: 0, count: dim)
        vectors.withUnsafeBufferPointer { values in
            let base = row * dim
            for d in 0..<dim { result[d] = Float(values[base + d]) * scale }
        }
        return result
    }

    private func softFill(_ similarity: [Double], gate: [Double]) -> [Double] {
        var sum = 0.0
        var count = 0
        for i in 0..<similarity.count where gate[i] > 0 {
            sum += similarity[i]
            count += 1
        }
        let mean = count > 0 ? sum / Double(count) : 0

        var result = [Double](repeating: 0, count: similarity.count)
        for i in 0..<similarity.count {
            result[i] = gate[i] * similarity[i] + (1 - gate[i]) * mean
        }
        return result
    }

    private func zScore(_ values: [Double], over rows: [Int]) -> [Double] {
        var sum = 0.0
        for row in rows { sum += values[row] }
        let mean = sum / Double(rows.count)

        var sumSquares = 0.0
        for row in rows {
            let delta = values[row] - mean
            sumSquares += delta * delta
        }
        let spread = (sumSquares / Double(rows.count)).squareRoot()
        guard spread > 0 else { return [Double](repeating: 0, count: values.count) }

        return values.map { ($0 - mean) / spread }
    }

    private func eraSimilarity(seedYear: Int, tau: Double) -> [Double] {
        var result = [Double](repeating: 0, count: titleCount)
        rails.withYears { years in
            for row in 0..<titleCount {
                let diff = abs(Double(years[row]) - Double(seedYear))
                result[row] = exp(-diff / tau)
            }
        }
        return result
    }

    private func denseSimilarity(
        seed: [Float], vectors: MappedArray<Int8>, scale: Float, dim: Int
    ) -> [Double] {
        var result = [Double](repeating: 0, count: titleCount)
        var floatRow = [Float](repeating: 0, count: dim)

        vectors.withUnsafeBufferPointer { values in
            seed.withUnsafeBufferPointer { seedPointer in
                floatRow.withUnsafeMutableBufferPointer { rowPointer in
                    guard let base = values.baseAddress, let seedBase = seedPointer.baseAddress,
                        let rowBase = rowPointer.baseAddress
                    else { return }
                    for row in 0..<titleCount {
                        vDSP_vflt8(base + row * dim, 1, rowBase, 1, vDSP_Length(dim))
                        var dot: Float = 0
                        vDSP_dotpr(rowBase, 1, seedBase, 1, &dot, vDSP_Length(dim))
                        result[row] = Double(dot * scale)
                    }
                }
            }
        }
        return result
    }
}
