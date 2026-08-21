//
//  OrihimeRails.swift
//  aletheia
//
//  Created by Angelo Carasig on 21/8/2026.
//

import Foundation

struct OrihimeCandidate: Sendable {
    let row: Int
    let catalogId: Int64
    let score: Float
}

struct OrihimeRails: Sendable {
    private let titles: MappedArray<Int64>
    private let seedRows: MappedArray<Int32>
    private let rows: MappedArray<Int32>
    private let scores: MappedArray<Float16>
    private let rating: MappedArray<UInt8>
    private let type: MappedArray<UInt8>
    private let register: MappedArray<UInt8>
    private let excluded: MappedArray<UInt8>
    private let year: MappedArray<Int16>
    private let formatByIndex: [Int: CatalogFormat]
    private let k: Int

    private static let yearUnknown: Int16 = -32768

    init(bundle: OrihimeBundle) throws {
        titles = try bundle.array("titles.npy", of: Int64.self)
        seedRows = try bundle.array("rails/seed_rows.npy", of: Int32.self)
        rows = try bundle.array("rails/rows.npy", of: Int32.self)
        scores = try bundle.array("rails/scores.npy", of: Float16.self)
        rating = try bundle.array("rating.npy", of: UInt8.self)
        type = try bundle.array("type.npy", of: UInt8.self)
        register = try bundle.array("register.npy", of: UInt8.self)
        excluded = try bundle.array("excluded.npy", of: UInt8.self)
        year = try bundle.array("year.npy", of: Int16.self)
        k = bundle.manifest.counts.k

        let byName: [String: CatalogFormat] = [
            "manga": .manga, "manhwa": .manhwa, "manhua": .manhua,
            "oel": .oel, "novel": .novel, "other": .other,
        ]
        var map: [Int: CatalogFormat] = [:]
        for (index, name) in bundle.manifest.typeCodes.enumerated() {
            map[index] = byName[name]
        }
        formatByIndex = map
    }

    func row(forCatalogId catalogId: Int64) -> Int? {
        titles.withUnsafeBufferPointer { values in
            var low = 0
            var high = values.count - 1
            while low <= high {
                let mid = (low + high) / 2
                if values[mid] == catalogId { return mid }
                if values[mid] < catalogId { low = mid + 1 } else { high = mid - 1 }
            }
            return nil
        }
    }

    private func seedIndex(forRow row: Int) -> Int? {
        seedRows.withUnsafeBufferPointer { values in
            var low = 0
            var high = values.count - 1
            let target = Int32(row)
            while low <= high {
                let mid = (low + high) / 2
                if values[mid] == target { return mid }
                if values[mid] < target { low = mid + 1 } else { high = mid - 1 }
            }
            return nil
        }
    }

    func candidates(
        forRow row: Int, ceiling: ContentCeiling, formats: Set<CatalogFormat>, limit: Int
    ) -> [OrihimeCandidate]? {
        guard let seed = seedIndex(forRow: row) else { return nil }
        let seedRegister = register[row]
        var results: [OrihimeCandidate] = []
        results.reserveCapacity(min(limit, k))

        for i in 0..<k {
            guard results.count < limit else { break }
            let candidateRow = Int(rows[seed * k + i])
            guard excluded[candidateRow] == 0 else { continue }
            guard rating[candidateRow] <= UInt8(ceiling.rawValue) else { continue }
            guard register[candidateRow] == seedRegister else { continue }
            guard let format = formatByIndex[Int(type[candidateRow])], formats.contains(format)
            else { continue }
            results.append(
                OrihimeCandidate(
                    row: candidateRow,
                    catalogId: titles[candidateRow],
                    score: Float(scores[seed * k + i])))
        }
        return results
    }

    func catalogId(forRow row: Int) -> Int64 { titles[row] }
    func format(forRow row: Int) -> CatalogFormat? { formatByIndex[Int(type[row])] }
    func register(forRow row: Int) -> RegisterAxis { RegisterAxis(rawValue: Int(register[row])) ?? .general }
    func classification(forRow row: Int) -> Classification {
        ContentCeiling(rawValue: Int(rating[row]))?.classification ?? .Unknown
    }
    func year(forRow row: Int) -> Int? {
        let value = year[row]
        return value == Self.yearUnknown ? nil : Int(value)
    }

    var titleCount: Int { titles.count }

    func candidateMask(ceiling: ContentCeiling, formats: Set<CatalogFormat>, register seedRegister: RegisterAxis)
        -> [Bool]
    {
        var mask = [Bool](repeating: false, count: titleCount)
        rating.withUnsafeBufferPointer { ratings in
            type.withUnsafeBufferPointer { types in
                register.withUnsafeBufferPointer { registers in
                    excluded.withUnsafeBufferPointer { excludedFlags in
                        for row in 0..<titleCount {
                            guard excludedFlags[row] == 0 else { continue }
                            guard ratings[row] <= UInt8(ceiling.rawValue) else { continue }
                            guard registers[row] == UInt8(seedRegister.rawValue) else { continue }
                            guard let format = formatByIndex[Int(types[row])], formats.contains(format)
                            else { continue }
                            mask[row] = true
                        }
                    }
                }
            }
        }
        return mask
    }

    func candidateMask(
        forSeedRow seedRow: Int, ceiling: ContentCeiling, formats: Set<CatalogFormat>,
        relatedRows: [Int]
    ) -> [Bool] {
        var mask = candidateMask(ceiling: ceiling, formats: formats, register: register(forRow: seedRow))
        mask[seedRow] = false
        for row in relatedRows where row < mask.count {
            mask[row] = false
        }
        return mask
    }

    func withYears<R>(_ body: (UnsafeBufferPointer<Int16>) -> R) -> R {
        year.withUnsafeBufferPointer(body)
    }

    static var yearUnknownRaw: Int16 { yearUnknown }
}
