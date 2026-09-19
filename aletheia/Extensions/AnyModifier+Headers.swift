//
//  AnyModifier+Headers.swift
//  aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import Foundation
import Kingfisher

extension AnyModifier {
    static func referer(_ url: URL?) -> AnyModifier {
        headers(url.map { ["Referer": $0.absoluteString] } ?? [:])
    }

    static func cover(_ source: Source?, referer: URL? = nil) -> AnyModifier {
        guard let source else { return .referer(referer) }

        return AnyModifier { request in
            guard let url = request.url else { return request }
            return headers(source.coverHeaders(for: url)).modified(for: request)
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
