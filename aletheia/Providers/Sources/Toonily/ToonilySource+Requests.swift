//
//  ToonilySource+Requests.swift
//  aletheia
//
//  Created by Angelo Carasig on 9/8/2026.
//

import Foundation
import SwiftSoup

extension ToonilySource {
    func request(_ url: URL, method: String = "GET", body: Data? = nil, mature: Bool)
        -> URLRequest
    {
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue(descriptor.referer.absoluteString, forHTTPHeaderField: "Referer")
        if let body {
            request.httpBody = body
            request.setValue(
                "application/x-www-form-urlencoded; charset=UTF-8",
                forHTTPHeaderField: "Content-Type")
            request.setValue("XMLHttpRequest", forHTTPHeaderField: "X-Requested-With")
        }
        if mature {
            request.setValue(Self.matureCookie, forHTTPHeaderField: "Cookie")
        }
        return request
    }

    func seriesURL(_ slug: String) -> URL {
        descriptor.baseURL
            .appendingPathComponent(Self.seriesPath)
            .appendingPathComponent(slug)
    }
}
