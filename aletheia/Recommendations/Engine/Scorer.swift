//
//  Scorer.swift
//  aletheia
//
//  Created by Angelo Carasig on 14/8/2026.
//

import Foundation

struct Scorer: Sendable {
    struct Ranked: Sendable {
        let row: Int
        let catalogId: Int32
        let score: Float
        let confidence: Float
        let tag: Float
        let embedding: Float
        let era: Float
    }

    struct Applied: Sendable {
        let wTagEff: Float
        let used: Float
        let embeddingRan: Bool
        let eraRan: Bool
    }

    struct Result: Sendable {
        let applied: Applied
        let ranked: [Ranked]
    }

    private let bundle: ModelBundle
    private let indptr: MappedArray<UInt32>
    private let indices: MappedArray<UInt16>
    private let values: MappedArray<UInt8>
    private let embeddings: MappedArray<Int8>
    private let hasEmbed: MappedArray<UInt8>
    private let year: MappedArray<Int16>
    private let flags: MappedArray<UInt8>
    private let ids: MappedArray<Int32>

    private let n: Int
    private let vocab: Int
    private let dims: Int
    private let tagScale: Float
    private let embedScale: Float
    private let constants: ModelManifest.Constants
    private let yearUnknown: Int16

    init(bundle: ModelBundle) throws {
        self.bundle = bundle
        indptr = try bundle.array("tags.bin", "indptr", of: UInt32.self)
        indices = try bundle.array("tags.bin", "indices", of: UInt16.self)
        values = try bundle.array("tags.bin", "values", of: UInt8.self)
        embeddings = try bundle.array("embeddings.bin", "values", of: Int8.self)
        hasEmbed = try bundle.array("has_embed.bin", "hasEmbedding", of: UInt8.self)
        year = try bundle.array("meta.bin", "year", of: Int16.self)
        flags = try bundle.array("meta.bin", "flags", of: UInt8.self)
        ids = try bundle.array("ids.bin", "catalogId", of: Int32.self)

        n = bundle.manifest.titleCount
        vocab = bundle.manifest.tagVocabSize
        constants = bundle.manifest.constants
        yearUnknown = Int16(bundle.manifest.yearUnknown)

        guard let tags = bundle.manifest.files["tags.bin"],
              let embed = bundle.manifest.files["embeddings.bin"],
              let scale = tags.valueScale, let embedded = embed.valueScale,
              let dims = embed.dims
        else {
            throw RecommenderError.malformed(file: "manifest.json",
                                             reason: "missing a value scale or dims")
        }
        tagScale = Float(scale)
        embedScale = Float(embedded)
        self.dims = dims
    }

    func rank(row seed: Int, ceiling: Int, types: Set<Int>, k: Int) -> Result {
        var rawTag = [Float](repeating: 0, count: n)
        var rawEmb = [Float](repeating: 0, count: n)
        var era = [Float](repeating: 0, count: n)

        tagBlock(seed: seed, into: &rawTag)
        var tag = rawTag
        var emb = rawEmb

        let nnz = Float(indptr[seed + 1] - indptr[seed])
        let wTagEff = constants.wTag * min(nnz / constants.tagSaturate, 1)

        let embeddingRan = hasEmbed[seed] == 1
        if embeddingRan {
            embeddingBlock(seed: seed, into: &rawEmb)
            emb = rawEmb
        }

        let eraRan = year[seed] != yearUnknown
        if eraRan { eraBlock(seed: seed, into: &era) }

        standardise(&tag)
        var score = tag
        for i in 0..<n { score[i] *= wTagEff }
        var used = wTagEff

        if embeddingRan {
            standardise(&emb)
            for i in 0..<n { score[i] += constants.wEmbed * emb[i] }
            used += constants.wEmbed
        }
        if eraRan {
            standardise(&era)
            for i in 0..<n { score[i] += constants.wYear * era[i] }
            used += constants.wYear
        }
        if used > 0 {
            for i in 0..<n { score[i] /= used }
        }

        let ranked = select(score: score, seed: seed, ceiling: ceiling, types: types, k: k,
                            wTagEff: wTagEff, rawTag: rawTag, rawEmb: rawEmb, era: era)

        return Result(applied: Applied(wTagEff: wTagEff, used: used,
                                       embeddingRan: embeddingRan, eraRan: eraRan),
                      ranked: ranked)
    }

    func rank(vector: TagVocabulary.Sparse, ceiling: Int, types: Set<Int>, k: Int) -> Result {
        var rawTag = [Float](repeating: 0, count: n)
        tagBlock(vector: vector, into: &rawTag)

        let wTagEff = constants.wTag * min(Float(vector.columns.count) / constants.tagSaturate, 1)
        var score = rawTag
        standardise(&score)
        let ranked = select(score: score, seed: -1, ceiling: ceiling, types: types, k: k,
                            wTagEff: wTagEff, rawTag: rawTag,
                            rawEmb: [Float](repeating: 0, count: n),
                            era: [Float](repeating: 0, count: n))
        return Result(applied: Applied(wTagEff: wTagEff, used: wTagEff,
                                       embeddingRan: false, eraRan: false),
                      ranked: ranked)
    }

    func columns(of row: Int) -> [Int] {
        indptr.withUnsafeBufferPointer { ptr in
            indices.withUnsafeBufferPointer { idx in
                (Int(ptr[row])..<Int(ptr[row + 1])).map { Int(idx[$0]) }
            }
        }
    }

    func register(of row: Int) -> Int { Int((flags[row] >> 5) & 0b11) }
    func format(of row: Int) -> Int { Int(flags[row] & 0b111) }
    func rating(of row: Int) -> Int { Int((flags[row] >> 3) & 0b11) }
    func publicationYear(of row: Int) -> Int? {
        let value = year[row]
        return value == yearUnknown ? nil : Int(value)
    }
    func catalogId(of row: Int) -> Int32 { ids[row] }

    @discardableResult
    func touchPages() -> String {
        var advised = true
        advised = advise(embeddings) && advised
        advised = advise(values) && advised
        advised = advise(indices) && advised
        advised = advise(indptr) && advised
        guard !advised else { return "advised" }

        let sum = UnsafeMutablePointer<Int>.allocate(capacity: 1)
        sum.initialize(to: 0)
        defer { sum.deallocate() }
        touchInParallel(embeddings, into: sum)
        touchInParallel(values, into: sum)
        touchInParallel(indices, into: sum)
        touchInParallel(indptr, into: sum)
        return "walked (madvise declined), checksum \(sum.pointee & 0xFF)"
    }

    private func advise<T>(_ array: MappedArray<T>) -> Bool {
        array.withUnsafeBufferPointer { buffer in
            guard let base = buffer.baseAddress, buffer.count > 0 else { return false }
            let bytes = buffer.count * MemoryLayout<T>.stride
            return madvise(UnsafeMutableRawPointer(mutating: base), bytes, MADV_WILLNEED) == 0
        }
    }

    private func touchInParallel<T>(_ array: MappedArray<T>, into sum: UnsafeMutablePointer<Int>) {
        array.withUnsafeBufferPointer { buffer in
            let bytes = buffer.count * MemoryLayout<T>.stride
            let page = Int(vm_page_size)
            let pages = (bytes + page - 1) / page
            guard pages > 0, let base = buffer.baseAddress else { return }
            let raw = UnsafeRawPointer(base)
            let cores = ProcessInfo.processInfo.activeProcessorCount
            let chunks = max(1, min(cores * 4, (pages + 255) / 256))
            let per = (pages + chunks - 1) / chunks

            let partials = UnsafeMutablePointer<Int>.allocate(capacity: chunks)
            partials.initialize(repeating: 0, count: chunks)
            defer { partials.deallocate() }

            DispatchQueue.concurrentPerform(iterations: chunks) { chunk in
                var local = 0
                var p = chunk * per
                let end = min(p + per, pages)
                while p < end {
                    local &+= Int(raw.load(fromByteOffset: p * page, as: UInt8.self))
                    p += 1
                }
                partials[chunk] = local
            }
            for c in 0..<chunks { sum.pointee &+= partials[c] }
        }
    }

    // MARK: blocks

    private func tagBlock(seed: Int, into out: inout [Float]) {
        var dense = [Int32](repeating: 0, count: vocab)
        indices.withUnsafeBufferPointer { idx in
            values.withUnsafeBufferPointer { val in
                indptr.withUnsafeBufferPointer { ptr in
                    for i in Int(ptr[seed])..<Int(ptr[seed + 1]) {
                        dense[Int(idx[i])] = Int32(val[i])
                    }
                    let squared = tagScale * tagScale
                    dense.withUnsafeBufferPointer { seedRow in
                        out.withUnsafeMutableBufferPointer { result in
                            for row in 0..<n {
                                var acc: Int32 = 0
                                for i in Int(ptr[row])..<Int(ptr[row + 1]) {
                                    acc += seedRow[Int(idx[i])] * Int32(val[i])
                                }
                                result[row] = Float(acc) * squared
                            }
                        }
                    }
                }
            }
        }
    }

    private func tagBlock(vector: TagVocabulary.Sparse, into out: inout [Float]) {
        var dense = [Float](repeating: 0, count: vocab)
        for (i, column) in vector.columns.enumerated() where column < vocab {
            dense[column] = vector.values[i]
        }
        indices.withUnsafeBufferPointer { idx in
            values.withUnsafeBufferPointer { val in
                indptr.withUnsafeBufferPointer { ptr in
                    dense.withUnsafeBufferPointer { seedRow in
                        out.withUnsafeMutableBufferPointer { result in
                            for row in 0..<n {
                                var acc: Float = 0
                                for i in Int(ptr[row])..<Int(ptr[row + 1]) {
                                    acc += seedRow[Int(idx[i])] * Float(val[i])
                                }
                                result[row] = acc * tagScale
                            }
                        }
                    }
                }
            }
        }
    }

    private func embeddingBlock(seed: Int, into out: inout [Float]) {
        let dims = self.dims
        let rows = n
        let squared = embedScale * embedScale
        let base = seed * dims

        let cores = ProcessInfo.processInfo.activeProcessorCount
        let chunks = max(1, min(cores * 4, (rows + 4095) / 4096))
        let span = (rows + chunks - 1) / chunks

        var sums = [Double](repeating: 0, count: chunks)
        var counts = [Int](repeating: 0, count: chunks)

        embeddings.withUnsafeBufferPointer { matrix in
            hasEmbed.withUnsafeBufferPointer { known in
                out.withUnsafeMutableBufferPointer { result in
                    sums.withUnsafeMutableBufferPointer { sums in
                        counts.withUnsafeMutableBufferPointer { counts in
                            DispatchQueue.concurrentPerform(iterations: chunks) { chunk in
                                let low = chunk * span
                                let high = min(low + span, rows)
                                guard low < high else { return }

                                var total: Double = 0
                                var counted = 0
                                for row in low..<high {
                                    guard known[row] == 1 else { continue }
                                    var acc: Int32 = 0
                                    let start = row * dims
                                    for d in 0..<dims {
                                        acc += Int32(matrix[base + d]) * Int32(matrix[start + d])
                                    }
                                    let value = Float(acc) * squared
                                    result[row] = value
                                    total += Double(value)
                                    counted += 1
                                }
                                sums[chunk] = total
                                counts[chunk] = counted
                            }
                        }
                    }
                }
            }
        }

        let counted = counts.reduce(0, +)
        guard counted > 0 else { return }
        let mean = Float(sums.reduce(0, +) / Double(counted))
        hasEmbed.withUnsafeBufferPointer { known in
            out.withUnsafeMutableBufferPointer { result in
                for row in 0..<rows where known[row] == 0 { result[row] = mean }
            }
        }
    }

    private func eraBlock(seed: Int, into out: inout [Float]) {
        year.withUnsafeBufferPointer { years in
            let anchor = Float(years[seed])
            var total: Double = 0
            var counted = 0
            out.withUnsafeMutableBufferPointer { result in
                for row in 0..<n {
                    guard years[row] != yearUnknown else { continue }
                    let value = expf(-abs(Float(years[row]) - anchor) / constants.yearTau)
                    result[row] = value
                    total += Double(value)
                    counted += 1
                }
                let mean = counted > 0 ? Float(total / Double(counted)) : 0
                for row in 0..<n where years[row] == yearUnknown { result[row] = mean }
            }
        }
    }

    private func standardise(_ values: inout [Float]) {
        var total: Double = 0
        for v in values { total += Double(v) }
        let mean = total / Double(values.count)
        var variance: Double = 0
        for v in values {
            let d = Double(v) - mean
            variance += d * d
        }
        let sd = (variance / Double(values.count)).squareRoot()
        guard sd > 0 else {
            for i in values.indices { values[i] = 0 }
            return
        }
        let m = Float(mean), s = Float(sd)
        for i in values.indices { values[i] = (values[i] - m) / s }
    }

    // MARK: selection

    private func select(score: [Float], seed: Int, ceiling: Int, types: Set<Int>, k: Int,
                        wTagEff: Float, rawTag: [Float], rawEmb: [Float], era: [Float]) -> [Ranked] {
        let seedRegister: UInt8? = seed >= 0 ? (flags[seed] >> 5) & 0b11 : nil
        var eligible = [Int]()
        eligible.reserveCapacity(n / 4)

        flags.withUnsafeBufferPointer { f in
            for row in 0..<n {
                guard row != seed else { continue }
                let bits = f[row]
                guard (bits >> 7) & 1 == 0 else { continue }
                guard Int((bits >> 3) & 0b11) <= ceiling else { continue }
                guard types.contains(Int(bits & 0b111)) else { continue }
                if let seedRegister, (bits >> 5) & 0b11 != seedRegister { continue }
                eligible.append(row)
            }
        }
        guard !eligible.isEmpty else { return [] }

        let want = min(k, eligible.count)
        var best = [Float](repeating: -.greatestFiniteMagnitude, count: want)
        var filled = 0
        for row in eligible {
            let value = score[row]
            if filled == want {
                guard value > best[want - 1] else { continue }
            } else {
                filled += 1
            }
            var i = min(filled - 1, want - 1)
            while i > 0, best[i - 1] < value {
                best[i] = best[i - 1]
                i -= 1
            }
            best[i] = value
        }
        let cutoff = best[want - 1]

        let group = eligible.filter { score[$0] >= cutoff }
        let ordered = group.sorted { a, b in
            score[a] == score[b] ? ids[a] < ids[b] : score[a] > score[b]
        }

        let denominator = wTagEff + constants.wEmbed
        return ordered.prefix(want).map { row in
            let confidence = denominator > 0
                ? (wTagEff * max(rawTag[row], 0) + constants.wEmbed * max(rawEmb[row], 0)) / denominator
                : 0
            return Ranked(row: row, catalogId: ids[row], score: score[row],
                          confidence: confidence, tag: rawTag[row],
                          embedding: rawEmb[row], era: era[row])
        }
    }
}
