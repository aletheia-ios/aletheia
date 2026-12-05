//
//  V4Search.swift
//  Aletheia
//
//  Created by Angelo Carasig on 18/10/2026.
//

import Accelerate
import Foundation
import GRDB

struct V4Search: Sendable {
    struct Parsed {
        var tags: [Int] = []
        var concepts: [[Int]] = []
        var negated: [Int] = []
        var types: [Int] = []
        var notTypes: [Int] = []
        var denseText = ""
        var words: [String] = []
        var coverage = 0.0
    }

    let data: V4SearchData
    private let lexicalIndex: DatabaseQueue
    private let wordsIndex: DatabaseQueue

    init(data: V4SearchData, folder: URL) throws {
        self.data = data
        var configuration = Configuration()
        configuration.readonly = true
        lexicalIndex = try DatabaseQueue(
            path: folder.appending(path: V4SearchData.lexical).path(percentEncoded: false),
            configuration: configuration)
        wordsIndex = try DatabaseQueue(
            path: folder.appending(path: V4SearchData.words).path(percentEncoded: false),
            configuration: configuration)
    }

    private var s: V4SearchData.Settings { data.settings }

    func parse(_ text: String) -> Parsed {
        enum Item {
            case word(String)
            case tag([Int])
            case type([Int])
        }
        let words = V4SearchData.tokens(text)
        var items: [(Int, Int, Item)] = []
        var i = 0
        while i < words.count {
            var found: (Int, Item)?
            for n in stride(from: min(s.longest, words.count - i), through: 1, by: -1) {
                let key = words[i..<i + n].joined(separator: " ")
                if let types = data.typeWords[key] {
                    found = (n, .type(types))
                    break
                }
                if let cols = data.parseKeys[key] {
                    found = (n, .tag(cols))
                    break
                }
            }
            if let (n, item) = found {
                items.append((i, i + n, item))
                i += n
            } else {
                items.append((i, i + 1, .word(words[i])))
                i += 1
            }
        }
        var out = Parsed()
        var dropped = Set<Int>()
        var content: [(Int, String)] = []
        var named = 0
        var left = 0
        var start = 0
        var listing = false
        for (a, b, item) in items {
            switch item {
            case .word(let value):
                if s.negators.contains(value) {
                    (left, start, listing) = (s.reach, a, false)
                    continue
                }
                if s.breaks.contains(value) {
                    left = 0
                } else if listing {
                    left = s.listGlue.contains(value) ? s.reach : 0
                    listing = false
                } else if left > 0 && !s.filler.contains(value) && !s.stop.contains(value) {
                    left -= 1
                }
                if !s.stop.contains(value) && !s.breaks.contains(value)
                    && value.unicodeScalars.count > 1 && V4SearchData.isWord(value)
                {
                    content.append((a, value))
                }
            case .tag(let value), .type(let value):
                let isTag = if case .tag = item { true } else { false }
                named += words[a..<b].filter { !s.stop.contains($0) }.count
                if left > 0 && !listing {
                    if isTag { out.negated += value } else { out.notTypes += value }
                    dropped.formUnion(start..<b)
                    (left, start, listing) = (1, b, true)
                    continue
                }
                (left, listing) = (0, false)
                if isTag {
                    out.tags += value
                    out.concepts.append(value)
                } else {
                    out.types += value
                }
            }
        }
        out.negated = unique(out.negated)
        let negated = Set(out.negated)
        out.tags = unique(out.tags).filter { !negated.contains($0) }
        out.concepts = unique(
            out.concepts.map { $0.filter { !negated.contains($0) } }.filter { !$0.isEmpty })
        out.notTypes = unique(out.notTypes)
        out.types = unique(out.types).filter { !out.notTypes.contains($0) }
        out.words = unique(content.filter { !dropped.contains($0.0) }.map(\.1))
        let kept = words.enumerated().filter { !dropped.contains($0.offset) }.map(\.element)
            .joined(separator: " ")
        out.denseText = kept.isEmpty ? text : kept
        out.coverage = Double(named) / Double(max(named + content.count, 1))
        return out
    }

    func reference(_ text: String) -> (row: Int, rest: String)? {
        let words = V4SearchData.tokens(text)
        for i in 0..<words.count {
            for cue in s.cues {
                guard i + cue.count <= words.count, Array(words[i..<i + cue.count]) == cue else {
                    continue
                }
                let j = i + cue.count
                for n in stride(from: min(12, words.count - j), through: 1, by: -1) {
                    let key = words[j..<j + n].joined(separator: " ")
                    guard let row = data.titles.row(key), data.parseKeys[key] == nil else {
                        continue
                    }
                    if n == 1 && data.rank[row] > s.referencePopular { continue }
                    return (row, (words[..<i] + words[(j + n)...]).joined(separator: " "))
                }
            }
        }
        return nil
    }

    func denseText(_ text: String) -> String {
        parse(reference(text)?.rest ?? text).denseText
    }

    func run(_ text: String, embedding q: [Float], neighbours: [Int]?, k: Int) throws -> [Int] {
        var ref: Int?
        var rest = text
        if let (row, remainder) = reference(text) { (ref, rest) = (row, remainder) }
        var p = parse(rest)
        if !p.negated.isEmpty {
            p.negated = unique(p.negated + p.negated.flatMap { data.family[$0] ?? [] })
        }
        var ok = eligible(p)
        if let ref {
            ok[ref] = false
            for row in data.relations(ref) { ok[Int(row)] = false }
        }
        let bad = untidy(p)
        let d = dense(q)
        let score = (0..<data.n).map { ok[$0] ? d[$0] - (bad[$0] ? s.priorDense : 0) : -.infinity }
        var lists = [top(score, s.pool)]
        let wLex = s.fuseBase + s.fuseSlope * p.coverage
        for row in 0..<data.n where data.placeholder[row] { ok[row] = false }
        lists.append(try lexical(p, ok: ok, bad: bad))
        lists.append(try words(p, ok: ok))
        var weights = [2 - wLex, wLex, s.words * (1 - p.coverage)]
        if let ref, let neighbours {
            lists.append(near(ref, neighbours: neighbours, p: p, q: q, ok: ok))
            let lean = p.concepts.isEmpty ? 0.25 : 0.5
            weights = weights.map { $0 * lean } + [s.referenceWeight]
        }

        var fused: [Int: Double] = [:]
        var seen: [Int] = []
        for (list, weight) in zip(lists, weights) {
            for (rank, row) in list.enumerated() {
                if fused[row] == nil { seen.append(row) }
                fused[row, default: 0] += weight / Double(s.rrfK + rank + 1)
            }
        }
        for row in seen {
            fused[row]! *= (1 + s.pop * Double(data.popular[row])) * (bad[row] ? s.demote : 1)
        }
        let order = seen.enumerated().sorted {
            (-fused[$0.element]!, -score[$0.element], $0.offset)
                < (-fused[$1.element]!, -score[$1.element], $1.offset)
        }.map(\.element)
        var groups = Set<Int>()
        var kept: [Int] = []
        for row in order {
            let group = data.dupGroup[row]
            guard group < 0 || !groups.contains(group) else { continue }
            var pick = row
            if group >= 0, let members = data.groups[group]?.filter({ ok[$0] }),
                var best = members.first
            {
                for member in members.dropFirst() where data.rank[member] < data.rank[best] {
                    best = member
                }
                pick = best
            }
            kept.append(pick)
            groups.insert(group)
        }
        return Array(kept.prefix(k))
    }

    private func near(_ ref: Int, neighbours: [Int], p: Parsed, q: [Float], ok: [Bool]) -> [Int] {
        var near = neighbours.filter { ok[$0] }
        if !p.concepts.isEmpty {
            let carries = conceptShare(p.concepts, loose: 0)
            near = near.filter { carries[$0] >= 1 }
            var fits = (0..<data.n).map { ok[$0] && carries[$0] >= 1 }
            let other = p.concepts.flatMap { $0.compactMap { data.opposite[$0] } }
            if !other.isEmpty {
                let led = data.central.any(other, count: data.n)
                near = near.filter { !led[$0] }
                for row in 0..<data.n where led[row] { fits[row] = false }
                let toX = scores(
                    offset: data.premiseOffset, rows: data.n, scale: data.premiseScale,
                    q: premise(ref))
                let wide = top((0..<data.n).map { fits[$0] ? Double(toX[$0]) : -.infinity }, s.pool)
                let place = Dictionary(
                    near.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
                let spot = Dictionary(
                    wide.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
                let key = { (row: Int) in
                    -(1 / Double(s.rrfK + (place[row] ?? s.pool))
                        + 1 / Double(s.rrfK + (spot[row] ?? s.pool)))
                }
                near = Set(near).union(wide).sorted { (key($0), $0) < (key($1), $1) }
            }
        }
        if !p.words.isEmpty && !near.isEmpty {
            var v = zip(premise(ref), q).map { $0 + $1 }
            let norm = max(v.reduce(0) { $0 + $1 * $1 }.squareRoot(), 1e-9)
            v = v.map { $0 / norm }
            let sims = near.map { row in zip(premise(row), v).reduce(Float(0)) { $0 + $1.0 * $1.1 }
            }
            let order = near.indices.sorted { (sims[$0], $1) > (sims[$1], $0) }
            var bySim: [Int: Int] = [:]
            for (i, j) in order.enumerated() { bySim[near[j]] = i }
            let at = Dictionary(near.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
            let key = { (row: Int) in
                -(1 / Double(s.rrfK + at[row]!) + 1 / Double(s.rrfK + bySim[row]!))
            }
            near = near.enumerated().sorted {
                (key($0.element), $0.offset) < (key($1.element), $1.offset)
            }.map(\.element)
        }
        return Array(near.prefix(s.pool))
    }

    private func eligible(_ p: Parsed) -> [Bool] {
        var ok = (0..<data.n).map { data.rating[$0] <= s.ceiling && !data.blocked[$0] }
        if !p.types.isEmpty {
            for row in 0..<data.n where !p.types.contains(data.kind[row]) { ok[row] = false }
        }
        if !p.notTypes.isEmpty {
            for row in 0..<data.n where p.notTypes.contains(data.kind[row]) { ok[row] = false }
        }
        for col in p.negated { for row in data.has.rows(col) { ok[Int(row)] = false } }
        return ok
    }

    private func conceptShare(_ concepts: [[Int]], loose: Double) -> [Float] {
        var score = [Float](repeating: 0, count: data.n)
        var total = 0.0
        for cols in concepts {
            let idf = Double(cols.map { Float(data.tagIdf[$0]) }.reduce(0, +) / Float(cols.count))
            let central = data.central.any(cols, count: data.n)
            let anywhere = data.has.any(cols, count: data.n)
            for row in 0..<data.n where central[row] || anywhere[row] {
                score[row] = Float(Double(score[row]) + idf * (central[row] ? 1.0 : loose))
            }
            total += idf
        }
        if total > 0 {
            let t = Float(total)
            for row in 0..<data.n { score[row] /= t }
        }
        return score
    }

    private func untidy(_ p: Parsed) -> [Bool] {
        let asks = Set(p.tags)
        let dropDoujinshi = data.doujinshiCol.map { !asks.contains($0) } ?? true
        let keepSexual = !asks.isDisjoint(with: data.sexual)
        return (0..<data.n).map { row in
            (data.doujinshi[row] && dropDoujinshi) || data.empty[row]
                || (data.explicit[row] && !keepSexual) || data.placeholder[row] || data.variant[row]
        }
    }

    private func dense(_ q: [Float]) -> [Double] {
        var scored = scores(
            offset: data.premiseOffset, rows: data.n, scale: data.premiseScale, q: q)
        let labelled = scores(
            offset: data.labelsOffset, rows: data.labelRows.count, scale: data.labelScale, q: q)
        for (i, row) in data.labelRows.enumerated() { scored[Int(row)] = labelled[i] }
        var z = [Float](repeating: 0, count: data.n)
        for kind in [true, false] {
            let rows = (0..<data.n).filter { data.isLabelled[$0] == kind }
            let mean = rows.reduce(0.0) { $0 + Double(scored[$1]) } / Double(rows.count)
            let std =
                (rows.reduce(0.0) { $0 + pow(Double(scored[$1]) - mean, 2) } / Double(rows.count))
                .squareRoot()
            for row in rows { z[row] = Float((Double(scored[row]) - mean) / (std + 1e-9)) }
        }
        let nudge = Float(s.recent)
        return (0..<data.n).map { Double(z[$0] + nudge * data.recency[$0]) }
    }

    private func scores(offset: Int, rows: Int, scale: [Float], q: [Float], chunk: Int = 4096)
        -> [Float]
    {
        var out = [Float](repeating: 0, count: rows)
        var scratch = [Float](repeating: 0, count: chunk * data.dim)
        let dim = data.dim
        data.blob.withUnsafeBytes { raw in
            let base = (raw.baseAddress! + offset).assumingMemoryBound(to: Int8.self)
            out.withUnsafeMutableBufferPointer { destination in
                for start in stride(from: 0, to: rows, by: chunk) {
                    let m = min(chunk, rows - start)
                    vDSP_vflt8(base + start * dim, 1, &scratch, 1, vDSP_Length(m * dim))
                    vDSP_mmul(
                        scratch, 1, q, 1, destination.baseAddress! + start, 1, vDSP_Length(m), 1,
                        vDSP_Length(dim))
                }
                vDSP_vmul(
                    destination.baseAddress!, 1, scale, 1, destination.baseAddress!, 1,
                    vDSP_Length(rows))
            }
        }
        return out
    }

    private func premise(_ row: Int) -> [Float] {
        let dim = data.dim
        let scale = data.premiseScale[row]
        return data.blob.withUnsafeBytes { raw in
            let base = (raw.baseAddress! + data.premiseOffset + row * dim).assumingMemoryBound(
                to: Int8.self)
            return (0..<dim).map { Float(base[$0]) * scale }
        }
    }

    private func lexical(_ p: Parsed, ok: [Bool], bad: [Bool]) throws -> [Int] {
        var score = conceptShare(p.concepts, loose: s.loose)
        let names =
            p.tags.map { V4SearchData.phrase(data.tagNames[$0]) } + p.words.map(V4SearchData.phrase)
        if !names.isEmpty {
            let found = try lexicalIndex.read { db in
                try Row.fetchAll(
                    db,
                    sql: """
                        SELECT rowid - 1, -bm25(docs, \(s.lexicalWeights)) AS s FROM docs \
                        WHERE docs MATCH ? ORDER BY s DESC, rowid LIMIT ?
                        """,
                    arguments: [
                        "{title premise synopsis} : (" + names.joined(separator: " OR ") + ")",
                        s.depth,
                    ])
            }
            if let best: Double = found.first?[1] {
                for row in found {
                    let value: Double = row[1]
                    score[row[0] as Int] += Float(s.bm25Share * value / best)
                }
            }
        }
        let nudge = Float(0.1 * s.recent)
        var out = [Double](repeating: -.infinity, count: data.n)
        for row in 0..<data.n where ok[row] && score[row] > 0 {
            out[row] = Double(score[row] + nudge * data.recency[row]) - (bad[row] ? s.priorLex : 0)
        }
        return top(out, s.pool)
    }

    private func words(_ p: Parsed, ok: [Bool]) throws -> [Int] {
        let terms = unique(
            V4SearchData.tokens(p.denseText).filter {
                $0.unicodeScalars.count > 2 && !s.stop.contains($0) && !s.filler.contains($0)
                    && !s.negators.contains($0) && !s.breaks.contains($0)
            })
        guard !terms.isEmpty else { return [] }
        let found = try wordsIndex.read { db in
            try Row.fetchAll(
                db,
                sql: """
                    SELECT rowid - 1, -bm25(docs, \(s.wordsWeights)) FROM docs \
                    WHERE docs MATCH ? ORDER BY 2 DESC, rowid LIMIT ?
                    """,
                arguments: [
                    "{title premise synopsis} : ("
                        + terms.map(V4SearchData.phrase).joined(separator: " OR ") + ")",
                    s.pool * 10,
                ])
        }
        var got: [(row: Int, score: Double, at: Int)] = []
        for row in found {
            let r: Int = row[0]
            let value: Double = row[1]
            if ok[r] {
                got.append((r, value * Double(1 + Float(s.wordsPop) * data.popular[r]), got.count))
            }
        }
        return got.sorted { ($0.score, $1.at) > ($1.score, $0.at) }.prefix(s.pool).map(\.row)
    }
}

private func top(_ score: [Double], _ n: Int) -> [Int] {
    var heap: [Int] = []
    heap.reserveCapacity(n + 1)
    let worse = { (a: Int, b: Int) in score[a] < score[b] || (score[a] == score[b] && a > b) }
    func siftDown(_ i: Int) {
        var i = i
        while true {
            let l = 2 * i + 1
            let r = l + 1
            var m = i
            if l < heap.count && worse(heap[l], heap[m]) { m = l }
            if r < heap.count && worse(heap[r], heap[m]) { m = r }
            if m == i { return }
            heap.swapAt(i, m)
            i = m
        }
    }
    func siftUp(_ i: Int) {
        var i = i
        while i > 0 && worse(heap[i], heap[(i - 1) / 2]) {
            heap.swapAt(i, (i - 1) / 2)
            i = (i - 1) / 2
        }
    }
    for r in score.indices where score[r].isFinite {
        if heap.count < n {
            heap.append(r)
            siftUp(heap.count - 1)
        } else if worse(heap[0], r) {
            heap[0] = r
            siftDown(0)
        }
    }
    return heap.sorted { worse($1, $0) }
}

private func unique<T: Hashable>(_ items: [T]) -> [T] {
    var seen = Set<T>()
    return items.filter { seen.insert($0).inserted }
}
