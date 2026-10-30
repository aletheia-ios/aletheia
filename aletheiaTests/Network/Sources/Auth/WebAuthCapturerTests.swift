//
//  WebAuthCapturerTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 30/10/2026.
//

import Foundation
import JavaScriptCore
import Testing
@testable import aletheia

@Suite("WebAuthCapturer")
struct WebAuthCapturerTests {

    private static let page = """
        var window = this
        var listeners = []
        function addEventListener(type, listener) { listeners.push(listener) }
        var performance = { now: () => 1234.4 }
        var frames = []
        function Element() {}
        Element.prototype.attachShadow = function attachShadow(init) {
            return { mode: init.mode, querySelectorAll: () => frames }
        }
        var nativeAttach = Function.prototype.toString.call(Element.prototype.attachShadow)
        function post(data) { listeners.forEach((listener) => listener({ data })) }
        """

    private func watched() throws -> JSContext {
        let context = try #require(JSContext())
        context.evaluateScript(Self.page)
        context.evaluateScript(WebAuthCapturer.watcherScript)
        #expect(context.exception == nil)

        return context
    }

    @discardableResult
    private func evaluate(_ script: String, in context: JSContext) -> JSValue? {
        context.evaluateScript(script)
    }

    @Test
    func closedRootStaysClosed() throws {
        let context = try watched()

        let mode = evaluate("new Element().attachShadow({ mode: 'closed' }).mode", in: context)
        let kept = evaluate("window.__aletheiaShadows.length", in: context)

        #expect(mode?.toString() == "closed")
        #expect(kept?.toInt32() == 1)
    }

    @Test
    func wrapperReadsAsNative() throws {
        let context = try watched()

        let source = evaluate("Element.prototype.attachShadow.toString() === nativeAttach", in: context)

        #expect(source?.toBool() == true)
    }

    @Test
    func interactiveBeginIsSeen() throws {
        let context = try watched()

        evaluate("post({ source: 'cloudflare-challenge', event: 'interactiveBegin' })", in: context)

        #expect(evaluate("window.__aletheiaInteractive", in: context)?.toBool() == true)
        #expect(evaluate("window.__aletheiaEvents.join()", in: context)?.toString() == "interactiveBegin@1234ms")
    }

    @Test
    func foreignMessageIsIgnored() throws {
        let context = try watched()

        evaluate("post({ source: 'elsewhere', event: 'interactiveBegin' })", in: context)
        evaluate("post('a plain string')", in: context)

        #expect(evaluate("window.__aletheiaInteractive", in: context)?.toBool() == false)
        #expect(evaluate("window.__aletheiaEvents.length", in: context)?.toInt32() == 0)
    }

    @Test
    func traceListsWhatWasSeen() throws {
        let context = try watched()
        evaluate("frames = [{ getBoundingClientRect: () => ({ width: 300.2, height: 64.8 }) }]", in: context)
        evaluate("new Element().attachShadow({ mode: 'closed' })", in: context)
        evaluate("post({ source: 'cloudflare-challenge', event: 'init' })", in: context)

        let trace = evaluate("(() => { \(WebAuthCapturer.traceScript) })()", in: context)

        #expect(
            trace?.toString()
                == "cloudflare events [init@1234ms], shadow roots 1, shadow iframes [300x65]")
    }

    @Test
    func traceWithoutWatcher() throws {
        let context = try #require(JSContext())
        evaluate("var window = this", in: context)

        let trace = evaluate("(() => { \(WebAuthCapturer.traceScript) })()", in: context)

        #expect(context.exception == nil)
        #expect(trace?.toString() == "cloudflare events [], shadow roots 0, shadow iframes []")
    }
}
