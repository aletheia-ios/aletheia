//
//  DemoURLProtocolTests.swift
//  Tests
//
//  Created by Angelo Carasig on 20/10/2026.
//

import Foundation
import Testing

@testable import Aletheia

@Suite("DemoURLProtocol", .serialized)
final class DemoURLProtocolTests {
    private let root = FileManager.default.temporaryDirectory
        .appending(path: "demo-http-\(UUID())", directoryHint: .isDirectory)

    deinit {
        DemoURLProtocol.store = nil
        try? FileManager.default.removeItem(at: root)
    }

    private func session(_ mode: DemoMode) -> URLSession {
        DemoURLProtocol.store = DemoStore(mode: mode, root: root)
        let configuration = URLSessionConfiguration.ephemeral
        DemoURLProtocol.install(on: configuration)
        return URLSession(configuration: configuration)
    }

    private func seed(_ request: URLRequest, body: Data, status: Int = 200) throws {
        let store = DemoStore(mode: .record, root: root)
        let key = DemoURLProtocol.key(for: request)
        try store.write(Data(#"{"status":\#(status),"headers":{}}"#.utf8), "http.meta", key: key)
        try store.write(body, "http", key: key)
    }

    @Test
    func replay() async throws {
        let request = URLRequest(url: URL(string: "https://img.test/page-1.png")!)
        try seed(request, body: Data("png".utf8))

        let (data, response) = try await session(.replay).data(for: request)

        #expect(data == Data("png".utf8))
        #expect((response as? HTTPURLResponse)?.statusCode == 200)
    }

    @Test
    func miss() async {
        let request = URLRequest(url: URL(string: "https://img.test/never.png")!)

        let error = await #expect(throws: URLError.self) {
            _ = try await self.session(.replay).data(for: request)
        }

        #expect(error?.code == .notConnectedToInternet)
    }

    @Test
    func trackerBlocked() async {
        var request = URLRequest(url: Constants.Trackers.malToken)
        request.httpMethod = "POST"

        let error = await #expect(throws: URLError.self) {
            _ = try await self.session(.record).data(for: request)
        }

        #expect(error?.code == .notConnectedToInternet)
    }

    @Test
    func standIn() async throws {
        let request = URLRequest(url: URL(string: "https://melbourne.example/")!)

        let (_, response) = try await session(.replay).data(for: request)

        #expect((response as? HTTPURLResponse)?.statusCode == 204)
    }

    @Test
    func bodyKey() {
        var first = URLRequest(url: URL(string: "https://t.test/translate")!)
        first.httpMethod = "POST"
        first.httpBody = Data(#"{"b":1,"a":2}"#.utf8)
        var second = first
        second.httpBody = Data(#"{"a":2,"b":1}"#.utf8)

        #expect(DemoURLProtocol.key(for: first) == DemoURLProtocol.key(for: second))
    }

    @Test
    func off() {
        DemoURLProtocol.store = nil
        let configuration = URLSessionConfiguration.ephemeral
        let before = configuration.protocolClasses?.count

        DemoURLProtocol.install(on: configuration)

        #expect(configuration.protocolClasses?.count == before)
    }

    @Test
    func streamBody() {
        let json = #"{"b":1,"a":2}"#
        var plain = URLRequest(url: URL(string: "https://t.test/translate")!)
        plain.httpMethod = "POST"
        plain.httpBody = Data(json.utf8)
        var streamed = plain
        streamed.httpBody = nil
        streamed.httpBodyStream = InputStream(data: Data(json.utf8))

        let body = DemoURLProtocol.body(of: streamed)

        #expect(body == Data(json.utf8))
        #expect(DemoURLProtocol.key(for: streamed, body: body) == DemoURLProtocol.key(for: plain))
    }

    @Test
    func scheme() {
        DemoURLProtocol.store = DemoStore(mode: .replay, root: root)

        #expect(!DemoURLProtocol.canInit(with: URLRequest(url: URL(string: "data:text/plain,hi")!)))
        #expect(!DemoURLProtocol.canInit(with: URLRequest(url: URL(string: "file:///tmp/x")!)))
        #expect(DemoURLProtocol.canInit(with: URLRequest(url: URL(string: "https://img.test/a")!)))
    }
}
