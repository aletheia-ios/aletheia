//
//  Compositor+RecommendationsTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 6/10/2026.
//

import Foundation
import Testing
@testable import aletheia

@MainActor
@Suite("Compositor.Recommendations")
struct CompositorRecommendationsTests {
    private final class ManifestServer: NetworkConfiguration {
        private let body: Data?

        init(_ json: String?) {
            body = json.map { Data($0.utf8) }
        }

        func get<Model: Decodable>(url: URL, headers: [String: String]?) async throws -> Model {
            try JSONDecoder().decode(Model.self, from: try await get(url: url, headers: headers))
        }

        func get(url: URL, headers: [String: String]?) async throws -> Data {
            guard let body else { throw NetworkError.offline }
            return body
        }

        func post<Request: Encodable, Response: Decodable>(
            url: URL, body: Request, headers: [String: String]?
        ) async throws -> Response {
            throw NetworkError.offline
        }

        func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
            throw NetworkError.offline
        }
    }

    private let option = RecommendationModelOption.all[0]

    @Test
    func flagsOtherContract() async {
        let models = Compositor.Recommendations(
            network: ManifestServer(
                #"{"version": "x", "base": "https://models.test/", "files": [], "contract": "aletheia.recommender/4"}"#
            ))

        await models.refresh()

        let state = models.state(option)
        #expect(state.failure?.sentence == "Update \(Constants.App.name) to use this model.")
        #expect(state.available == nil)
    }

    @Test
    func quietWhenOffline() async {
        let models = Compositor.Recommendations(network: ManifestServer(nil))

        await models.refresh()

        #expect(models.state(option).failure == nil)
    }
}
