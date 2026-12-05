//
//  AnyModifier+Headers.swift
//  Aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import Foundation
import Kingfisher

extension AnyModifier {
    static func referer(_ url: URL?) -> AnyModifier {
        headers(SourceDescriptor.refererHeaders(url))
    }

    static func cover(_ source: Source?, referer: URL? = nil) -> AnyModifier {
        guard let source else { return .referer(referer) }

        return AnyModifier { request in
            guard let url = request.url else { return request }
            return headers(source.coverHeaders(for: url)).modified(for: request)
        }
    }

    static func cover(
        slug: String?, sourceID: Int64? = nil, registry: Compositor.Registry, referer: URL? = nil
    ) -> AnyModifier {
        AnyModifier { request in
            let resolved = SourceHeaders.for(
                slug: slug ?? sourceID.flatMap { registry.slug(forSourceID: $0) }, kind: .covers,
                url: request.url, registry: registry, referer: referer)
            return headers(resolved).modified(for: request)
        }
    }

    static func headers(_ headers: [String: String]) -> AnyModifier {
        AnyModifier { request in
            guard !headers.isEmpty else { return request }

            var request = request
            for (field, value) in headers {
                request.setValue(value, forHTTPHeaderField: field)
            }
            return request
        }
    }
}
