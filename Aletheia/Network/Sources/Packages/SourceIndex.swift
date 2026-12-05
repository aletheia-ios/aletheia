//
//  SourceIndex.swift
//  Aletheia
//
//  Created by Angelo Carasig on 5/9/2026.
//

import Foundation

struct SourceIndex: Sendable, Hashable {
    let name: String
    let updatedDate: Date
    let sources: [Entry]

    struct Entry: Sendable, Hashable, Identifiable {
        let slug: String
        let name: String
        let version: String
        let minAppVersion: String
        let contractVersion: ContractVersion
        let contentRating: ContentRating
        let languages: [LanguageCode]
        let size: Int
        let sha256: String
        let updatedDate: Date
        let downloadURL: URL
        let iconURL: URL

        let replaces: [String]

        let builtWith: String?

        var id: String { slug }
        var adult: Bool { contentRating == .adult }

        enum Blocked: Hashable, Sendable {
            case appTooOld(String)
            case contractUnsupported(ContractVersion)
        }

        var blocked: Blocked? {
            if !SourceContract.speaks(contractVersion) {
                return .contractUnsupported(contractVersion)
            }
            if Constants.App.version.compare(minAppVersion, options: .numeric)
                == .orderedAscending
            {
                return .appTooOld(minAppVersion)
            }
            return nil
        }
    }
}

extension SourceIndex {
    static func decode(_ data: Data, from url: URL) throws -> SourceIndex {
        let decoder = JSONDecoder()
        decoder.userInfo[.indexURL] = url
        decoder.dateDecodingStrategy = .custom { decoder in
            let raw = try decoder.singleValueContainer().decode(String.self)
            if let date = try? Date(
                raw, strategy: .iso8601.time(includingFractionalSeconds: true))
            {
                return date
            }
            return try Date(raw, strategy: .iso8601)
        }
        return try decoder.decode(SourceIndex.self, from: data)
    }
}

extension CodingUserInfoKey {
    static let indexURL = CodingUserInfoKey(rawValue: "moe.aletheia.indexURL")!
}

extension SourceIndex: Decodable {
    private enum CodingKeys: String, CodingKey {
        case name, updatedDate, sources
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decode(String.self, forKey: .name)
        updatedDate = try container.decode(Date.self, forKey: .updatedDate)

        var entries = try container.nestedUnkeyedContainer(forKey: .sources)
        var decoded: [Entry] = []
        while !entries.isAtEnd {
            if let entry = try? entries.decode(Entry.self) {
                decoded.append(entry)
            } else {
                _ = try? entries.decode(Skipped.self)
            }
        }
        sources = decoded
    }

    private struct Skipped: Decodable {}
}

extension SourceIndex.Entry: Decodable {
    private enum CodingKeys: String, CodingKey {
        case slug, name, version, minAppVersion, contractVersion, contentRating
        case languages, size, sha256, updatedDate, downloadURL, iconURL
        case replaces, builtWith
    }

    init(from decoder: any Decoder) throws {
        guard let base = decoder.userInfo[.indexURL] as? URL else {
            throw DecodingError.dataCorrupted(
                .init(
                    codingPath: decoder.codingPath,
                    debugDescription: "decode an index through SourceIndex.decode(_:from:)"))
        }

        let container = try decoder.container(keyedBy: CodingKeys.self)
        slug = try SourceManifest.validated(container.decode(String.self, forKey: .slug))

        let listed = try container.decode(String.self, forKey: .name)

        #if DEBUG
            name = DemoSources.shared?.city(for: slug)?.name ?? listed
        #else
            name = listed
        #endif

        version = try container.decode(String.self, forKey: .version)
        minAppVersion = try container.decode(String.self, forKey: .minAppVersion)
        contractVersion = try container.decode(ContractVersion.self, forKey: .contractVersion)
        contentRating = try container.decode(ContentRating.self, forKey: .contentRating)
        languages = try container.decode([LanguageCode].self, forKey: .languages)
        size = try container.decode(Int.self, forKey: .size)
        sha256 = try container.decode(String.self, forKey: .sha256)
        updatedDate = try container.decode(Date.self, forKey: .updatedDate)

        downloadURL = try Self.resolved(
            container.decode(String.self, forKey: .downloadURL), against: base, field: "downloadURL"
        )
        iconURL = try Self.resolved(
            container.decode(String.self, forKey: .iconURL), against: base, field: "iconURL")

        replaces = try container.decodeIfPresent([String].self, forKey: .replaces) ?? []
        builtWith = try container.decodeIfPresent(String.self, forKey: .builtWith)
    }

    private static func resolved(_ raw: String, against base: URL, field: String) throws -> URL {
        guard let url = URL(string: raw, relativeTo: base)?.absoluteURL,
            url.scheme == "https" || url.scheme == "http"
        else {
            throw PackageError.unresolvedURL(field: field, value: raw)
        }
        return url
    }
}
