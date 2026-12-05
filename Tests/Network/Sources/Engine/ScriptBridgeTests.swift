//
//  ScriptBridgeTests.swift
//  Tests
//
//  Created by Angelo Carasig on 15/11/2026.
//

import Foundation
import JavaScriptCore
import Testing

@testable import Aletheia

@Suite("ScriptBridge", .timeLimit(.minutes(1)))
struct ScriptBridgeTests {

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

    private func install() -> JSContext? {
        let bridge = ScriptBridge(
            slug: "moe.test.source", hosts: ["example.test"], rateLimit: nil, network: Offline())
        let context = JSContext()

        bridge.install(into: context!, queue: DispatchQueue(label: "test.bridge"))

        return context
    }

    @Test
    func releasesDiscardedContext() {
        weak var weakContext: JSContext?

        autoreleasepool {
            let context = install()
            weakContext = context
        }

        #expect(weakContext == nil)
    }
}
