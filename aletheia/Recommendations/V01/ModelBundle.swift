//
//  ModelBundle.swift
//  aletheia
//
//  Created by Angelo Carasig on 14/8/2026.
//

import BackgroundAssets
import Foundation
import System

struct ModelBundle: Sendable {
    static let supportedFormatVersion = 1
    static let supportedMetadataVersion = 1

    let manifest: ModelManifest
    let metadata: MetadataManifest?
    let tagVocabularyData: Data

    private let mapped: [String: Data]

    var titleCount: Int { manifest.titleCount }

    enum Source: Sendable {
        case appBundle(Foundation.Bundle = .main)
        case assetPack(id: String, root: String)
    }

    static func load(from source: Source) throws -> ModelBundle {
        guard let manifestData = try read("manifest.json", from: source) else {
            throw RecommenderError.unavailable
        }

        let manifest: ModelManifest = try decode(manifestData, file: "manifest.json")
        guard manifest.formatVersion == supportedFormatVersion else {
            throw RecommenderError.unsupportedFormat(
                found: manifest.formatVersion,
                supported: supportedFormatVersion)
        }

        var metadata: MetadataManifest?
        if let metadataData = try read("metadata.json", from: source) {
            let pack: MetadataManifest = try decode(metadataData, file: "metadata.json")
            guard pack.metadataVersion == supportedMetadataVersion else {
                throw RecommenderError.unsupportedFormat(
                    found: pack.metadataVersion,
                    supported: supportedMetadataVersion)
            }
            guard pack.titleCount == manifest.titleCount else {
                throw RecommenderError.malformed(
                    file: "metadata.json",
                    reason: "describes \(pack.titleCount) rows, model has \(manifest.titleCount)")
            }
            metadata = pack
        }

        let specs = manifest.files.merging(metadata?.files ?? [:], uniquingKeysWith: { a, _ in a })

        let names = Set(specs.keys).union(specs.values.compactMap(\.blob))

        var mapped: [String: Data] = [:]
        for name in names {
            guard let data = try read(name, from: source) else {
                throw RecommenderError.malformed(file: name, reason: "not in the bundle")
            }
            if let expected = specs[name]?.fileBytes, data.count != expected {
                throw RecommenderError.truncated(
                    file: name,
                    expected: expected,
                    found: data.count)
            }
            mapped[name] = data
        }

        guard let tagVocabularyData = try read("tagvocab.json", from: source) else {
            throw RecommenderError.malformed(file: "tagvocab.json", reason: "missing")
        }

        return ModelBundle(
            manifest: manifest, metadata: metadata,
            tagVocabularyData: tagVocabularyData, mapped: mapped)
    }

    private static func read(_ file: String, from source: Source) throws -> Data? {
        switch source {
        case .appBundle(let bundle):
            guard let fileURL = url(for: file, in: bundle) else { return nil }
            return try Data(contentsOf: fileURL, options: .mappedIfSafe)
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

    func array<Element: ModelScalar>(
        _ file: String,
        _ name: String,
        of type: Element.Type = Element.self
    ) throws -> MappedArray<Element> {
        guard let spec = self.spec(for: file) else {
            throw RecommenderError.malformed(file: file, reason: "not in either manifest")
        }
        guard let array = spec.array(name) else {
            throw RecommenderError.malformed(file: file, reason: "no array named \(name)")
        }
        guard array.dtype == Element.dtype else {
            throw RecommenderError.malformed(
                file: file, reason: "\(name) is \(array.dtype), asked for \(Element.dtype)")
        }
        guard let data = mapped[file] else {
            throw RecommenderError.malformed(file: file, reason: "not mapped")
        }
        guard array.offset % MemoryLayout<Element>.alignment == 0 else {
            throw RecommenderError.misaligned(file: file, array: name)
        }
        return MappedArray(data: data, offset: array.offset, count: array.count)
    }

    func blob(_ file: String) throws -> Data {
        guard let data = mapped[file] else {
            throw RecommenderError.malformed(file: file, reason: "not mapped")
        }
        return data
    }

    private func spec(for file: String) -> FileSpec? {
        manifest.files[file] ?? metadata?.files[file]
    }

    private static func url(for file: String, in bundle: Foundation.Bundle) -> URL? {
        let name = (file as NSString).deletingPathExtension
        let ext = (file as NSString).pathExtension
        return bundle.url(forResource: name, withExtension: ext)
    }

    private static func decode<T: Decodable>(_ data: Data, file: String) throws -> T {
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw RecommenderError.malformed(file: file, reason: String(describing: error))
        }
    }
}
