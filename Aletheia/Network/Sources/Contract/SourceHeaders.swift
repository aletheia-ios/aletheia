//
//  SourceHeaders.swift
//  Aletheia
//
//  Created by Angelo Carasig on 5/11/2026.
//

import Foundation

enum SourceHeaders {
    enum Kind: Sendable {
        case covers
        case pages
    }

    static func `for`(
        slug: String?,
        kind: Kind,
        url: URL?,
        registry: Compositor.Registry,
        referer: URL? = nil
    ) -> [String: String] {
        let installed: Source? =
            if let slug {
                registry.source(slug: slug)
            } else {
                url?.host().flatMap { registry.source(declaring: $0) }
            }

        guard let source = installed else {
            return SourceDescriptor.refererHeaders(referer)
        }

        switch kind {
        case .pages:
            return source.requestHeaders

        case .covers:
            guard let url else { return source.descriptor.headers(for: .covers) }
            return source.coverHeaders(for: url)
        }
    }
}
