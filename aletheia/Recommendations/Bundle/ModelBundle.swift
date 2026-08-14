//
//  ModelBundle.swift
//  aletheia
//
//  Created by Angelo Carasig on 14/8/2026.
//

import Foundation

struct ModelBundle: Sendable {
    static let supportedFormatVersion = 1
    static let supportedMetadataVersion = 1

    let manifest: ModelManifest
    let metadata: MetadataManifest?

    private let mapped: [String: Data]

    var titleCount: Int { manifest.titleCount }

    static func load(in bundle: Foundation.Bundle = .main) throws -> ModelBundle {
        guard let manifestURL = url(for: "manifest.json", in: bundle) else {
            throw RecommenderError.unavailable
        }

        let manifest: ModelManifest = try decode(manifestURL, as: ModelManifest.self)
        guard manifest.formatVersion == supportedFormatVersion else {
            throw RecommenderError.unsupportedFormat(found: manifest.formatVersion,
                                                     supported: supportedFormatVersion)
        }

        var metadata: MetadataManifest?
        if let metadataURL = url(for: "metadata.json", in: bundle) {
            let pack: MetadataManifest = try decode(metadataURL, as: MetadataManifest.self)
            guard pack.metadataVersion == supportedMetadataVersion else {
                throw RecommenderError.unsupportedFormat(found: pack.metadataVersion,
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
            guard let fileURL = url(for: name, in: bundle) else {
                throw RecommenderError.malformed(file: name, reason: "not in the bundle")
            }
            let data = try Data(contentsOf: fileURL, options: .mappedIfSafe)
            if let expected = specs[name]?.fileBytes, data.count != expected {
                throw RecommenderError.truncated(file: name,
                                                 expected: expected,
                                                 found: data.count)
            }
            mapped[name] = data
        }

        return ModelBundle(manifest: manifest, metadata: metadata, mapped: mapped)
    }

    func array<Element: ModelScalar>(_ file: String,
                                     _ name: String,
                                     of type: Element.Type = Element.self) throws -> MappedArray<Element> {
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

    private static func decode<T: Decodable>(_ url: URL, as type: T.Type) throws -> T {
        do {
            return try JSONDecoder().decode(T.self, from: try Data(contentsOf: url))
        } catch {
            throw RecommenderError.malformed(file: url.lastPathComponent,
                                             reason: String(describing: error))
        }
    }
}

struct MappedArray<Element>: Sendable {
    private let data: Data
    private let offset: Int
    let count: Int

    init(data: Data, offset: Int, count: Int) {
        self.data = data
        self.offset = offset
        self.count = count
    }

    func withUnsafeBufferPointer<R>(_ body: (UnsafeBufferPointer<Element>) throws -> R) rethrows -> R {
        try data.withUnsafeBytes { raw in
            let base = raw.baseAddress!.advanced(by: offset)
            return try body(UnsafeBufferPointer(start: base.assumingMemoryBound(to: Element.self),
                                                count: count))
        }
    }

    subscript(index: Int) -> Element {
        withUnsafeBufferPointer { $0[index] }
    }
}
