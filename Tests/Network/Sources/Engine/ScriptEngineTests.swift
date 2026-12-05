//
//  ScriptEngineTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Testing

@testable import Aletheia

@Suite("ScriptEngine")
struct ScriptEngineTests {

    private struct Offline: NetworkConfiguration {
        func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
            throw NetworkError.offline
        }

        func get<Model: Decodable>(url: URL, headers: [String: String]?) async throws -> Model {
            throw NetworkError.offline
        }

        func get(url: URL, headers: [String: String]?) async throws -> Data {
            throw NetworkError.offline
        }

        func post<Request: Encodable, Response: Decodable>(
            url: URL, body: Request, headers: [String: String]?
        ) async throws -> Response {
            throw NetworkError.offline
        }
    }

    private func engine(_ script: String) -> ScriptEngine {
        let bridge = ScriptBridge(
            slug: "moe.test.source", hosts: ["example.test"], rateLimit: nil, network: Offline())
        return ScriptEngine(slug: "moe.test.source", script: script, bridge: bridge)
    }

    @Test
    func exports() async throws {
        let engine = engine(
            "globalThis.__source = { search: function () {}, details: async function () {} };")

        let exports = try await engine.exports()

        #expect(exports == ["search", "details"])
    }

    @Test
    func noSource() async {
        let engine = engine("var nothing = 1;")

        await #expect(throws: ScriptError.self) { _ = try await engine.exports() }
    }

    @Test
    func call() async throws {
        let engine = engine(
            "globalThis.__source = { echo: function (value) { return value * 2; } };")

        let value = try await engine.call("echo", arguments: [21], settings: [:], as: Int.self)

        #expect(value == 42)
    }

    @Test
    func missingExport() async {
        let engine = engine("globalThis.__source = {};")

        await #expect(throws: ScriptError.self) {
            _ = try await engine.call("search", arguments: [], settings: [:], as: Int.self)
        }
    }
}
