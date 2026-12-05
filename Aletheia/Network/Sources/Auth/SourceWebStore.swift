//
//  SourceWebStore.swift
//  Aletheia
//
//  Created by Angelo Carasig on 30/10/2026.
//

import CryptoKit
import Foundation
import WebKit

enum SourceWebStore {
    static func identifier(for slug: String) -> UUID {
        var bytes = Array(SHA256.hash(data: Data("web-store.\(slug)".utf8)).prefix(16))
        bytes[6] = (bytes[6] & 0x0F) | 0x50
        bytes[8] = (bytes[8] & 0x3F) | 0x80

        return UUID(
            uuid: (
                bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]
            ))
    }

    @MainActor
    static func store(for slug: String) -> WKWebsiteDataStore {
        WKWebsiteDataStore(forIdentifier: identifier(for: slug))
    }

    @MainActor
    static func clear(slug: String) async {
        await clear(store(for: slug))
    }

    @MainActor
    static func clear(slugs: some Sequence<String>) async {
        for slug in Set(slugs) { await clear(slug: slug) }
    }

    @MainActor
    private static func clear(_ store: WKWebsiteDataStore) async {
        await store.removeData(
            ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast)
    }
}
