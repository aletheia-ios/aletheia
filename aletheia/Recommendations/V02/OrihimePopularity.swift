//
//  OrihimePopularity.swift
//  aletheia
//
//  Created by Angelo Carasig on 21/8/2026.
//

import Foundation

struct OrihimePopularity: Sendable {
    let percentile: [Double]

    init(bundle: OrihimeBundle) throws {
        let raw = try bundle.array("popularity.npy", of: Float16.self)
        let count = raw.count

        var ranks = [Double](repeating: 0, count: count)
        raw.withUnsafeBufferPointer { values in
            for i in 0..<count {
                let value = Double(values[i])
                ranks[i] = value.isNaN ? .greatestFiniteMagnitude : value
            }
        }

        let order = (0..<count).sorted { ranks[$0] < ranks[$1] }

        var result = [Double](repeating: 0, count: count)
        for (index, row) in order.enumerated() {
            result[row] = 1.0 - Double(index) / Double(count)
        }
        percentile = result
    }
}
