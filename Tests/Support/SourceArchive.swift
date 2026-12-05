//
//  SourceArchive.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import ZIPFoundation

@testable import Aletheia

enum SourceArchive {
    static let script =
        "globalThis.__source = { search() {}, details() {}, chapters() {}, content() {} };"

    static func scratch() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("SourceArchive-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func build(
        slug: String = "moe.test.source",
        version: String = "1.0.0",
        contractVersion: String = "1.0",
        replaces: [String] = [],
        script: String = script,
        filters: String = "[]",
        omitting: String? = nil,
        in directory: URL
    ) throws -> URL {
        let contents = directory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)

        let manifest: [String: Any] = [
            "slug": slug, "name": slug, "description": "", "version": version,
            "minAppVersion": "0.0", "contractVersion": contractVersion, "languages": ["en"],
            "baseURL": "https://example.test", "referer": "https://example.test",
            "hosts": ["example.test"], "contentRating": "mixed",
            "sort": ["options": [], "default": "latest"], "replaces": replaces,
        ]
        var files: [String: Data] = [
            SourcePackage.File.manifest: try JSONSerialization.data(withJSONObject: manifest),
            SourcePackage.File.filters: Data(filters.utf8),
            SourcePackage.File.icon: Data([0x89, 0x50, 0x4E, 0x47]),
            SourcePackage.File.script: Data(script.utf8),
        ]
        if let omitting { files[omitting] = nil }
        for (name, data) in files {
            try data.write(to: contents.appendingPathComponent(name))
        }

        let archive =
            directory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension(Constants.Sources.fileExtension)
        try FileManager.default.zipItem(at: contents, to: archive, shouldKeepParent: false)
        try FileManager.default.removeItem(at: contents)
        return archive
    }
}
