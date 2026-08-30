//
//  MangaFireSource+Requests.swift
//  aletheia
//
//  Created by Angelo Carasig on 13/8/2026.
//

import Foundation

extension MangaFireSource {
    static func endpoint(_ path: String, _ items: [URLQueryItem]) -> URL {
        var components = URLComponents(
            url: URL(string: "https://mangafire.to")!, resolvingAgainstBaseURL: false)!
        components.path = path
        components.queryItems = items + [Signer.sign(path: path, items: items)]
        return components.url!
    }

    func fetch<Model: Decodable & Sendable>(_ path: String, _ items: [URLQueryItem] = [])
        async throws -> Model
    {
        var request = URLRequest(url: Self.endpoint(path, items))
        request.setValue("application/json, text/plain, */*", forHTTPHeaderField: "Accept")
        request.setValue(descriptor.referer.absoluteString + "/", forHTTPHeaderField: "Referer")
        request.setValue("empty", forHTTPHeaderField: "Sec-Fetch-Dest")
        request.setValue("cors", forHTTPHeaderField: "Sec-Fetch-Mode")
        request.setValue("same-origin", forHTTPHeaderField: "Sec-Fetch-Site")

        let (data, response) = try await requester.send(request, for: self)

        guard (200...299).contains(response.statusCode) else {
            throw NetworkError.badResponse(status: response.statusCode, response: response)
        }

        do {
            return try JSONDecoder().decode(Model.self, from: data)
        } catch let error as DecodingError {
            throw NetworkError.decoding(type: String(describing: Model.self), error: error)
        }
    }
}
