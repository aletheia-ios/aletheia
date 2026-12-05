//
//  V4History.swift
//  Aletheia
//
//  Created by Angelo Carasig on 18/10/2026.
//

import Foundation

struct V4History: Sendable {
    struct Settings: Decodable, Sendable {
        let seeds: Int
        let halfLife: Double
        let power: Double
        let minReads: Int
        let cap: Int
        let capEvery: Int
        let creatorCap: Int
        let k: Int
        let rotateDays: [Int]
        let rotateSlots: Int
        let ceiling: Int32

        enum CodingKeys: String, CodingKey {
            case seeds = "k_seeds"
            case halfLife = "half_life"
            case minReads = "min_reads"
            case capEvery = "cap_every"
            case creatorCap = "creator_cap"
            case rotateDays = "rotate_days"
            case rotateSlots = "rotate_slots"
            case power, cap, k, ceiling
        }
    }

    struct Series: Sendable {
        let row: Int
        let added: Int64
        let reads: [Int64]
        let hidden: Bool
    }

    static let day: Int64 = 86400

    let settings: Settings

    func seeds(_ all: [Series], at t: Int64) -> Set<Int> {
        var rows = Set<Int>()
        for moment in [t] + settings.rotateDays.map({ t - Int64($0) * Self.day }) {
            let library = all.filter { $0.added < moment && !$0.hidden }
            rows.formUnion(top(weights(library, at: moment)))
        }
        return rows
    }

    func rail(
        _ all: [Series], at t: Int64, rails: [Int: [Int]], creators: [Int: Set<String>],
        rotate: Bool = true
    )
        -> [Int]
    {
        let library = all.filter { $0.added < t }
        let inLibrary = Set(library.map(\.row))
        let w = weights(library.filter { !$0.hidden }, at: t)
        var demote = Set<Int>()
        if rotate {
            for back in settings.rotateDays {
                demote.formUnion(
                    rail(
                        all, at: t - Int64(back) * Self.day, rails: rails, creators: creators,
                        rotate: false
                    )
                    .prefix(settings.rotateSlots))
            }
        }
        return blend(
            w, banned: inLibrary, demote: demote.subtracting(inLibrary), rails: rails,
            creators: creators)
    }

    private func weights(_ library: [Series], at t: Int64) -> [Int: Double] {
        var w: [Int: Double] = [:]
        for series in library {
            let reads = series.reads.filter { $0 < t }
            guard reads.count >= settings.minReads else { continue }
            var perDay: [Int64: Int] = [:]
            for read in reads { perDay[read / Self.day, default: 0] += 1 }
            var faded = 0.0
            for (day, count) in perDay.sorted(by: { $0.key < $1.key }) {
                faded +=
                    log1p(Double(count))
                    * pow(
                        0.5, Double(t - (day + 1) * Self.day) / Double(Self.day) / settings.halfLife
                    )
            }
            w[series.row, default: 0] += faded
        }
        return w
    }

    private func top(_ raw: [Int: Double]) -> [Int] {
        let w = raw.mapValues { pow($0, settings.power) }
        return Array(w.keys.sorted { (w[$0]!, -$0) > (w[$1]!, -$1) }.prefix(settings.seeds))
    }

    private func blend(
        _ raw: [Int: Double], banned: Set<Int>, demote: Set<Int>, rails: [Int: [Int]],
        creators: [Int: Set<String>]
    ) -> [Int] {
        let w = raw.mapValues { pow($0, settings.power) }
        let seeds = top(raw)
        let total = seeds.reduce(0.0) { $0 + w[$1]! }
        let weight = Dictionary(
            uniqueKeysWithValues: seeds.map { ($0, w[$0]! / (total > 0 ? total : 1)) })
        var queue = Dictionary(
            uniqueKeysWithValues: seeds.map { row in
                (row, (rails[row] ?? []).filter { !banned.contains($0) })
            })
        var deferred = Dictionary(uniqueKeysWithValues: seeds.map { ($0, [Int]()) })
        var slots: [Int: Int] = [:]
        var per: [String: Int] = [:]
        var taken = Set<Int>()
        var out: [Int] = []
        while out.count < settings.k {
            if out.count == settings.rotateSlots && deferred.values.contains(where: { !$0.isEmpty })
            {
                for row in seeds { queue[row] = deferred[row]! + queue[row]! }
                deferred = Dictionary(uniqueKeysWithValues: seeds.map { ($0, [Int]()) })
            }
            let room = seeds.filter { row in
                !queue[row]!.isEmpty
                    && (settings.cap == 0
                        || slots[row, default: 0] < settings.cap
                            * (out.count / settings.capEvery + 1))
            }
            guard
                let row = room.max(by: { a, b in
                    (weight[a]! / Double(slots[a, default: 0] + 1), -a)
                        < (weight[b]! / Double(slots[b, default: 0] + 1), -b)
                })
            else { break }
            let pick = queue[row]!.removeFirst()
            if taken.contains(pick) { continue }
            if demote.contains(pick) && out.count < settings.rotateSlots {
                deferred[row]!.append(pick)
                continue
            }
            taken.insert(pick)
            let people = creators[pick] ?? []
            if people.allSatisfy({ per[$0, default: 0] < settings.creatorCap }) {
                for person in people { per[person, default: 0] += 1 }
                out.append(pick)
                slots[row, default: 0] += 1
            }
        }
        return out
    }
}
