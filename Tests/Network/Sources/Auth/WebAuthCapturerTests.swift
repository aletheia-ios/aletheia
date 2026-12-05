//
//  WebAuthCapturerTests.swift
//  Tests
//
//  Created by Angelo Carasig on 30/10/2026.
//

import Foundation
import JavaScriptCore
import Testing

@testable import Aletheia

@Suite("WebAuthCapturer")
struct WebAuthCapturerTests {

    private static let page = """
        var window = this
        var listeners = []
        var forwarded = []
        function addEventListener(type, listener) { listeners.push(listener) }
        var webkit = { messageHandlers: { capture: { postMessage: (event) => forwarded.push(event) } } }
        function post(data) { listeners.forEach((listener) => listener({ data })) }
        """

    private func listening() throws -> JSContext {
        let context = try #require(JSContext())
        context.evaluateScript(Self.page)
        context.evaluateScript(WebAuthCapturer.listenerScript)
        #expect(context.exception == nil)

        return context
    }

    private func forwarded(_ context: JSContext) -> [String] {
        context.evaluateScript("forwarded")?.toArray() as? [String] ?? []
    }

    @Test
    func interactiveBeginIsForwarded() throws {
        let context = try listening()
        context.evaluateScript(
            #"post({ source: "cloudflare-challenge", event: "interactiveBegin" })"#)

        #expect(context.exception == nil)
        #expect(forwarded(context) == ["interactiveBegin"])
    }

    @Test
    func otherEventIsForwarded() throws {
        let context = try listening()
        context.evaluateScript(#"post({ source: "cloudflare-challenge", event: "init" })"#)

        #expect(context.exception == nil)
        #expect(forwarded(context) == ["init"])
    }

    @Test
    func foreignMessageIsIgnored() throws {
        let context = try listening()
        context.evaluateScript(#"post({ source: "somebody-else", event: "interactiveBegin" })"#)

        #expect(context.exception == nil)
        #expect(forwarded(context).isEmpty)
    }

    @Test
    func emptyMessageIsIgnored() throws {
        let context = try listening()
        context.evaluateScript("post(undefined)")
        context.evaluateScript("post(null)")

        #expect(context.exception == nil)
        #expect(forwarded(context).isEmpty)
    }
}
