//
//  OrihimeBundle.swift
//  aletheia
//
//  Created by Angelo Carasig on 21/8/2026.
//

import BackgroundAssets
import Foundation
import System

protocol NumpyScalar {
    static var numpyDtype: String { get }
}

extension Int8: NumpyScalar { static var numpyDtype: String { "i1" } }
extension Int16: NumpyScalar { static var numpyDtype: String { "i2" } }
extension Int32: NumpyScalar { static var numpyDtype: String { "i4" } }
extension Int64: NumpyScalar { static var numpyDtype: String { "i8" } }
extension UInt8: NumpyScalar { static var numpyDtype: String { "u1" } }
extension UInt32: NumpyScalar { static var numpyDtype: String { "u4" } }
extension Float: NumpyScalar { static var numpyDtype: String { "f4" } }
extension Float16: NumpyScalar { static var numpyDtype: String { "f2" } }

struct OrihimeBundle: Sendable {
    static let supportedPackSchema = 2

    let manifest: OrihimeManifest
    let display: OrihimeDisplayManifest?
    private let mapped: [String: Data]
    private let source: Source

    var packId: String {
        switch source {
        case .appBundle: "app-bundle"
        case .assetPack(let id, _): id
        }
    }

    enum Source: Sendable {
        case appBundle(Foundation.Bundle = .main)
        case assetPack(id: String, root: String)
    }

    private static let npzMembers: [String: [String]] = [
        "models/student/student-linear.npz": ["flag_weights.npy", "thresholds.npy"],
        "params/cover-projection.npz": ["mean.npy", "components.npy"],
    ]

    static func load(from source: Source) throws -> OrihimeBundle {
        guard let manifestData = try read("manifest.json", from: source) else {
            throw RecommenderError.unavailable
        }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let manifest: OrihimeManifest
        do {
            manifest = try decoder.decode(OrihimeManifest.self, from: manifestData)
        } catch {
            throw RecommenderError.malformed(file: "manifest.json", reason: String(describing: error))
        }
        guard manifest.packSchema == supportedPackSchema else {
            throw RecommenderError.unsupportedFormat(
                found: manifest.packSchema, supported: supportedPackSchema)
        }

        var mapped: [String: Data] = [:]

        for (name, spec) in manifest.files where spec.shape != nil {
            guard let data = try read(name, from: source) else {
                throw RecommenderError.malformed(file: name, reason: "not in the pack")
            }
            guard data.count == spec.bytes else {
                throw RecommenderError.truncated(file: name, expected: spec.bytes, found: data.count)
            }
            try validate(name, data: data, spec: spec)
            mapped[name] = data
        }

        for (npzName, members) in npzMembers {
            guard let npzData = try read(npzName, from: source) else {
                throw RecommenderError.malformed(file: npzName, reason: "not in the pack")
            }
            let extracted = try NumpyZipReader.entries(in: npzData, named: Set(members))
            for member in members {
                guard let data = extracted[member] else {
                    throw RecommenderError.malformed(
                        file: "\(npzName)/\(member)", reason: "not in the archive")
                }
                mapped["\(npzName)/\(member)"] = data
            }
        }

        let npzNames = Set(npzMembers.keys)
        for (name, spec) in manifest.files where spec.shape == nil && !npzNames.contains(name) {
            guard let data = try read(name, from: source) else {
                throw RecommenderError.malformed(file: name, reason: "not in the pack")
            }
            guard data.count == spec.bytes else {
                throw RecommenderError.truncated(file: name, expected: spec.bytes, found: data.count)
            }
            mapped[name] = data
        }

        var display: OrihimeDisplayManifest?
        if let data = mapped["display/metadata.json"] {
            let displayDecoder = JSONDecoder()
            displayDecoder.keyDecodingStrategy = .convertFromSnakeCase
            display = try? displayDecoder.decode(OrihimeDisplayManifest.self, from: data)
        }

        return OrihimeBundle(manifest: manifest, display: display, mapped: mapped, source: source)
    }

    func modelURL(_ file: String) throws -> URL {
        switch source {
        case .appBundle(let bundle):
            guard let url = bundle.url(forResource: file, withExtension: nil) else {
                throw RecommenderError.malformed(file: file, reason: "not in the bundle")
            }
            return url
        case .assetPack(let id, let root):
            do {
                return try AssetPackManager.shared.url(for: FilePath("\(root)/\(file)"))
            } catch {
                throw RecommenderError.malformed(file: file, reason: String(describing: error))
            }
        }
    }

    func array<Element: NumpyScalar>(
        _ file: String, of type: Element.Type = Element.self
    ) throws -> MappedArray<Element> {
        guard let data = mapped[file] else {
            throw RecommenderError.malformed(file: file, reason: "not mapped")
        }
        let header = try NumpyHeader.parse(data)
        let matches =
            header.dtype == Element.numpyDtype
            || (Element.numpyDtype == "u1" && header.dtype == "b1")
        guard matches else {
            throw RecommenderError.malformed(
                file: file, reason: "\(file) is \(header.dtype), asked for \(Element.numpyDtype)")
        }
        guard header.dataOffset % MemoryLayout<Element>.alignment == 0 else {
            throw RecommenderError.misaligned(file: file, array: file)
        }
        let count = header.shape.reduce(1, *)
        return MappedArray(data: data, offset: header.dataOffset, count: count)
    }

    func blob(_ file: String) throws -> Data {
        guard let data = mapped[file] else {
            throw RecommenderError.malformed(file: file, reason: "not mapped")
        }
        return data
    }

    private static func validate(_ name: String, data: Data, spec: OrihimeManifest.FileSpec) throws {
        guard let expectedShape = spec.shape, let expectedDtype = spec.dtype else { return }
        let header = try NumpyHeader.parse(data)
        guard header.shape == expectedShape else {
            throw RecommenderError.malformed(
                file: name,
                reason: "manifest says shape \(expectedShape), header says \(header.shape)")
        }
        let strippedExpected = expectedDtype.drop { "<>|=".contains($0) }
        guard header.dtype == strippedExpected else {
            throw RecommenderError.malformed(
                file: name,
                reason: "manifest says dtype \(expectedDtype), header says \(header.dtype)")
        }
    }

    private static func read(_ file: String, from source: Source) throws -> Data? {
        switch source {
        case .appBundle(let bundle):
            let name = (file as NSString).deletingPathExtension
            let ext = (file as NSString).pathExtension
            guard let url = bundle.url(forResource: name, withExtension: ext) else { return nil }
            return try Data(contentsOf: url, options: .mappedIfSafe)
        case .assetPack(let id, let root):
            do {
                return try AssetPackManager.shared.contents(
                    at: FilePath("\(root)/\(file)"),
                    searchingInAssetPackWithID: id,
                    options: .mappedIfSafe)
            } catch {
                return nil
            }
        }
    }
}
