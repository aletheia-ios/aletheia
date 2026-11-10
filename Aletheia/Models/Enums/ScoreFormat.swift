//
//  ScoreFormat.swift
//  Aletheia
//
//  Created by Angelo Carasig on 10/8/2026.
//

import Foundation

enum ScoreFormat: String, Codable, Sendable, CaseIterable {
    case point100 = "POINT_100"
    case point10Decimal = "POINT_10_DECIMAL"
    case point10 = "POINT_10"
    case point5 = "POINT_5"
    case point3 = "POINT_3"

    var steps: [Int] {
        switch self {
        case .point100: Array(0...100)
        case .point10Decimal: stride(from: 0, through: 100, by: 5).map { $0 }
        case .point10: stride(from: 0, through: 100, by: 10).map { $0 }
        case .point5: stride(from: 0, through: 100, by: 20).map { $0 }
        case .point3: [0, 35, 60, 85]
        }
    }

    func label(for raw: Int) -> String {
        guard raw > 0 else { return "No Score" }

        return switch self {
        case .point100: "\(raw)"
        case .point10Decimal: String(format: "%.1f", Double(raw) / 10)
        case .point10: "\(Int((Double(raw) / 10).rounded()))"
        case .point5: "\(Int((Double(raw) / 20).rounded()))"
        case .point3: raw >= 85 ? "Loved" : raw >= 60 ? "Liked" : "Disliked"
        }
    }

    static func mal(from raw: Int) -> Int {
        min(10, max(0, Int((Double(raw) / 10).rounded())))
    }

    static func raw(fromMal score: Int) -> Int {
        min(100, max(0, score * 10))
    }
}
