//
//  ModelManifest.swift
//  aletheia
//
//  Created by Angelo Carasig on 14/8/2026.
//

import Foundation

struct ModelManifest: Decodable, Sendable {
    let formatVersion: Int
    let titleCount: Int
    let tagVocabSize: Int
    let types: [String]
    let orientations: [String]
    let ratingLadder: [String]
    let yearUnknown: Int
    let constants: Constants
    let files: [String: FileSpec]

    struct Constants: Decodable, Sendable {
        let wTag: Float
        let wEmbed: Float
        let wTfidf: Float
        let wYear: Float
        let yearTau: Float
        let tagSaturate: Float
        let ancestorDecay: Float
        let typeBoost: Float
        let confidenceStrong: Float
        let confidenceFair: Float
    }
}

struct MetadataManifest: Decodable, Sendable {
    let metadataVersion: Int
    let formatVersion: Int
    let titleCount: Int
    let statuses: [String]
    let files: [String: FileSpec]
}

struct FileSpec: Decodable, Sendable {
    let arrays: [ArraySpec]
    let order: [String]
    let sha256: String
    let fileBytes: Int

    let valueScale: Double?
    let rows: Int?
    let dims: Int?
    let blob: String?

    func array(_ name: String) -> ArraySpec? {
        guard let i = order.firstIndex(of: name), i < arrays.count else { return nil }
        return arrays[i]
    }
}

struct ArraySpec: Decodable, Sendable {
    let dtype: String
    let count: Int
    let offset: Int
    let bytes: Int
}

protocol ModelScalar {
    static var dtype: String { get }
}

extension UInt8: ModelScalar { static var dtype: String { "uint8" } }
extension UInt16: ModelScalar { static var dtype: String { "uint16" } }
extension UInt32: ModelScalar { static var dtype: String { "uint32" } }
extension UInt64: ModelScalar { static var dtype: String { "uint64" } }
extension Int8: ModelScalar { static var dtype: String { "int8" } }
extension Int16: ModelScalar { static var dtype: String { "int16" } }
extension Int32: ModelScalar { static var dtype: String { "int32" } }
extension Float: ModelScalar { static var dtype: String { "float32" } }
