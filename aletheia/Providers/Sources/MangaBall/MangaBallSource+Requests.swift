//
//  MangaBallSource+Requests.swift
//  aletheia
//
//  Created by Angelo Carasig on 11/8/2026.
//

import Foundation
import SwiftSoup

extension MangaBallSource {
    func post(_ path: String, _ fields: [(String, String)], adult: Bool) -> URLRequest {
        var request = URLRequest(url: Self.api.appendingPathComponent(path))
        request.httpMethod = "POST"
        request.setValue(
            "application/x-www-form-urlencoded; charset=UTF-8", forHTTPHeaderField: "Content-Type")
        request.httpBody = Self.form(fields)
        Self.gate(&request, open: adult)
        return request
    }

    func get(_ url: URL, adult: Bool = true) -> URLRequest {
        var request = URLRequest(url: url)
        request.setValue(descriptor.referer.absoluteString, forHTTPHeaderField: "Referer")
        Self.gate(&request, open: adult)
        return request
    }

    private static func gate(_ request: inout URLRequest, open: Bool) {
        guard open else { return }
        request.setValue("show18PlusContent=true", forHTTPHeaderField: "Cookie")
    }

    private static func form(_ fields: [(String, String)]) -> Data {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        let encoded = fields.map { field in
            let key = field.0.addingPercentEncoding(withAllowedCharacters: allowed) ?? field.0
            let value = field.1.addingPercentEncoding(withAllowedCharacters: allowed) ?? field.1
            return "\(key)=\(value)"
        }
        return Data(encoded.joined(separator: "&").utf8)
    }

    func seriesURL(_ slug: String) -> URL {
        URL(string: "\(descriptor.baseURL.absoluteString)/title-detail/series-\(slug)/")!
    }

    func chapterURL(_ slug: String) -> URL {
        URL(string: "\(descriptor.baseURL.absoluteString)/chapter-detail/\(slug)/")!
    }
}
