//
//  OrihimeBlendSpec.swift
//  aletheia
//
//  Created by Angelo Carasig on 21/8/2026.
//

import Foundation

struct OrihimeBlendSpec: Decodable, Sendable {
    let blocks: [Block]
    let popularityWeight: Double

    struct Block: Decodable, Sendable {
        let name: String
        let weight: Double
        let params: [String: Double]

        func param(_ key: String, _ fallback: Double) -> Double {
            params[key] ?? fallback
        }
    }

    func block(_ name: String) -> Block? {
        blocks.first { $0.name == name }
    }

    static func load(bundle: OrihimeBundle) throws -> OrihimeBlendSpec {
        let data = try bundle.blob("params/blend.json")
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        do {
            return try decoder.decode(OrihimeBlendSpec.self, from: data)
        } catch {
            throw RecommenderError.malformed(file: "blend.json", reason: String(describing: error))
        }
    }
}
