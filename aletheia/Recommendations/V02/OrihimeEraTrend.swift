//
//  OrihimeEraTrend.swift
//  aletheia
//
//  Created by Angelo Carasig on 21/8/2026.
//

import Foundation

struct OrihimeEraTrend: Sendable {
    private let trendOf: [String: Double]

    init(bundle: OrihimeBundle) throws {
        let data = try bundle.blob("params/era-tag-trend.json")
        do {
            trendOf = try JSONDecoder().decode([String: Double].self, from: data)
        } catch {
            throw RecommenderError.malformed(
                file: "era-tag-trend.json", reason: String(describing: error))
        }
    }

    func trend(forTagNames names: [String], top topCount: Int) -> Double {
        guard topCount > 0 else { return 0 }
        let trends = names.map { trendOf[$0.lowercased()] ?? 0 }.sorted(by: >)
        let head = trends.prefix(topCount)
        guard !head.isEmpty else { return 0 }
        return head.reduce(0, +) / Double(topCount)
    }
}
