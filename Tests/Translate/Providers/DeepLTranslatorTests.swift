//
//  DeepLTranslatorTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Synchronization
import Testing

@testable import Aletheia

@Suite("DeepLTranslator")
struct DeepLTranslatorTests {

    private static let hello = "\u{3053}\u{3093}\u{306B}\u{3061}\u{306F}"
    private static let goodbye = "\u{3055}\u{3088}\u{3046}\u{306A}\u{3089}"

    private final class PostNetwork: NetworkConfiguration {
        private let replies: Mutex<[Result<String, URLError>]>
        private let log = Mutex<[(URL, Data, [String: String])]>([])

        init(_ replies: [Result<String, URLError>]) {
            self.replies = Mutex(replies)
        }

        var bodies: [[String: Any]] {
            log.withLock { $0 }.map {
                (try? JSONSerialization.jsonObject(with: $0.1)) as? [String: Any] ?? [:]
            }
        }

        var headers: [[String: String]] { log.withLock { $0 }.map(\.2) }
        var urls: [URL] { log.withLock { $0 }.map(\.0) }

        func post<Request: Encodable, Response: Decodable>(
            url: URL, body: Request, headers: [String: String]?
        ) async throws -> Response {
            let encoded = try JSONEncoder().encode(body)
            log.withLock { $0.append((url, encoded, headers ?? [:])) }
            let reply = replies.withLock {
                $0.isEmpty ? .failure(URLError(.unknown)) : $0.removeFirst()
            }
            return try JSONDecoder().decode(Response.self, from: Data(try reply.get().utf8))
        }

        func get<Model: Decodable>(url: URL, headers: [String: String]?) async throws -> Model {
            throw NetworkError.offline
        }

        func get(url: URL, headers: [String: String]?) async throws -> Data {
            throw NetworkError.offline
        }

        func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
            throw NetworkError.offline
        }
    }

    private func reply(_ texts: [String]) -> Result<String, URLError> {
        let items = texts.map { "{\"text\":\"\($0)\"}" }.joined(separator: ",")
        return .success("{\"translations\":[\(items)]}")
    }

    @Test
    func emptySendsNothing() async throws {
        let network = PostNetwork([])
        let translator = DeepLTranslator(network: network, instance: "instance")

        let result = try await translator.translate([], from: Locale.Language(identifier: "ja"))

        #expect(result.isEmpty)
        #expect(network.urls.isEmpty)
    }

    @Test
    func requestShape() async throws {
        let network = PostNetwork([reply(["Hello", "Bye"])])
        let translator = DeepLTranslator(network: network, instance: "instance-1")

        let result = try await translator.translate(
            [Self.hello, Self.goodbye], from: Locale.Language(identifier: "ja"))

        #expect(result == ["Hello", "Bye"])
        let body = try #require(network.bodies.first)
        #expect(body["text"] as? [String] == [Self.hello, Self.goodbye])
        #expect(body["source_lang"] as? String == "JA")
        #expect(body["target_lang"] as? String == "en-US")
        #expect(body["usage_type"] as? String == "translate")
        #expect(
            (body["app_information"] as? [String: Any])?["instance_id"] as? String == "instance-1")
        let headers = try #require(network.headers.first)
        #expect(headers["x-app-instance-id"] == "instance-1")
        #expect(headers["x-app-os-name"] == "iOS")
        #expect(headers["User-Agent"]?.hasPrefix("DeepL/") == true)
        #expect(network.urls.first?.host() == "oneshot-free.www.deepl.com")
    }

    @Test(arguments: [
        ("ko", "KO"), ("zh-Hant", "ZH-HANT"), ("zh-Hans", "ZH-HANS"), ("zh", "ZH-HANS"),
    ])
    func languageCodes(identifier: String, expected: String) async throws {
        let network = PostNetwork([reply(["x"])])
        let translator = DeepLTranslator(network: network, instance: "i")

        _ = try await translator.translate(["y"], from: Locale.Language(identifier: identifier))

        #expect(network.bodies.first?["source_lang"] as? String == expected)
    }

    @Test
    func unsupportedSourceOmitted() async throws {
        let network = PostNetwork([reply(["x"])])
        let translator = DeepLTranslator(network: network, instance: "i")

        _ = try await translator.translate(["y"], from: Locale.Language(identifier: "th"))

        #expect(network.bodies.first?["source_lang"] as? String == nil)
    }

    @Test
    func chunksAcrossCap() async throws {
        let long = String(repeating: "a", count: 1000)
        let network = PostNetwork([reply(["one"]), reply(["two", "three"])])
        let translator = DeepLTranslator(network: network, instance: "i")

        let result = try await translator.translate(
            [long, long, "b"], from: Locale.Language(identifier: "ja"))

        #expect(result == ["one", "two", "three"])
        #expect(network.bodies.map { ($0["text"] as? [String])?.count } == [1, 2])
    }

    @Test
    func singleOverCap() async throws {
        let network = PostNetwork([])
        let translator = DeepLTranslator(network: network, instance: "i")

        await #expect(throws: TranslationError.tooLong) {
            try await translator.translate(
                [String(repeating: "a", count: 1501)], from: Locale.Language(identifier: "ja"))
        }
        #expect(network.urls.isEmpty)
    }

    @Test
    func shortReply() async throws {
        let network = PostNetwork([reply(["only"])])
        let translator = DeepLTranslator(network: network, instance: "i")

        await #expect(throws: TranslationError.untranslatable) {
            try await translator.translate(["a", "b"], from: Locale.Language(identifier: "ja"))
        }
    }

    @Test(arguments: [
        (URLError.Code.notConnectedToInternet, TranslationError.offline),
        (.networkConnectionLost, .offline), (.dataNotAllowed, .offline),
        (.badServerResponse, .untranslatable),
    ])
    func transportMapping(code: URLError.Code, expected: TranslationError) async throws {
        let network = PostNetwork([.failure(URLError(code))])
        let translator = DeepLTranslator(network: network, instance: "i")

        await #expect(throws: expected) {
            try await translator.translate(["a"], from: Locale.Language(identifier: "ja"))
        }
    }

    @Test
    func malformedReply() async throws {
        let network = PostNetwork([.success("<html>")])
        let translator = DeepLTranslator(network: network, instance: "i")

        await #expect(throws: TranslationError.untranslatable) {
            try await translator.translate(["a"], from: Locale.Language(identifier: "ja"))
        }
    }
}
