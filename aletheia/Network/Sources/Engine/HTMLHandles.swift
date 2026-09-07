//
//  HTMLHandles.swift
//  aletheia
//
//  Created by Angelo Carasig on 5/9/2026.
//

import Foundation
import SwiftSoup
import Synchronization

final class HTMLHandles: @unchecked Sendable {
    private struct Table {
        var nodes: [Int: Node] = [:]
        var next = 1
    }

    private let table = Mutex(Table())

    func releaseAll() {
        table.withLock { $0 = Table() }
    }

    func parse(_ text: String) -> Int {
        guard let document = try? SwiftSoup.parse(text) else { return 0 }
        return store(document)
    }

    func select(_ handle: Int, _ selector: String) -> [Int] {
        guard let element = element(handle), let found = try? element.select(selector) else {
            return []
        }
        return found.array().map(store)
    }

    func attr(_ handle: Int, _ name: String) -> String {
        (try? element(handle)?.attr(name)) ?? "" ?? ""
    }

    func text(_ handle: Int) -> String {
        (try? element(handle)?.text()) ?? "" ?? ""
    }

    func ownText(_ handle: Int) -> String {
        element(handle)?.ownText() ?? ""
    }

    func wholeText(_ handle: Int) -> String {
        guard let element = element(handle) else { return "" }
        var out = ""
        Self.collect(element, into: &out)
        return out
    }

    private static func collect(_ node: Node, into out: inout String) {
        for child in node.getChildNodes() {
            if let text = child as? TextNode {
                out += text.getWholeText()
            } else {
                collect(child, into: &out)
            }
        }
    }

    func data(_ handle: Int) -> String {
        element(handle)?.data() ?? ""
    }

    func className(_ handle: Int) -> String {
        (try? element(handle)?.className()) ?? "" ?? ""
    }

    func tagName(_ handle: Int) -> String {
        element(handle)?.tagName() ?? ""
    }

    func childNodes(_ handle: Int) -> [[String: Any]] {
        guard let element = element(handle) else { return [] }
        return element.getChildNodes().compactMap { node in
            if let text = node as? TextNode {
                return ["kind": "text", "text": text.getWholeText()]
            }
            if let child = node as? Element {
                return ["kind": "element", "handle": store(child)]
            }
            return nil
        }
    }

    func parent(_ handle: Int) -> Int? {
        guard let parent = element(handle)?.parent() else { return nil }
        return store(parent)
    }

    private func element(_ handle: Int) -> Element? {
        table.withLock { $0.nodes[handle] as? Element }
    }

    private func store(_ node: Node) -> Int {
        table.withLock { table in
            let handle = table.next
            table.next += 1
            table.nodes[handle] = node
            return handle
        }
    }
}
