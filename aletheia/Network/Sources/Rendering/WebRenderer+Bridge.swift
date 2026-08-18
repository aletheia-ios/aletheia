//
//  WebRenderer+Bridge.swift
//  aletheia
//
//  Created by Angelo Carasig on 6/8/2026.
//

import Foundation
import WebKit

extension WebRenderer {
    @MainActor
    struct Bridge {
        let page: WebPage

        static let deadline: Duration = .seconds(30)

        @MainActor
        private final class Slot {
            var value: Any?
        }

        @discardableResult
        func call(_ script: String, _ arguments: [String: Any] = [:]) async throws -> Any? {
            enum Outcome: Sendable {
                case answered
                case overran
            }

            let (stream, continuation) = AsyncStream<Outcome>.makeStream()
            let slot = Slot()

            let work = Task { @MainActor in
                slot.value = try? await page.callJavaScript(
                    script, arguments: arguments, contentWorld: .page)
                continuation.yield(.answered)
            }
            let watchdog = Task { @MainActor in
                try? await Task.sleep(for: Self.deadline)
                continuation.yield(.overran)
            }
            defer {
                work.cancel()
                watchdog.cancel()
            }

            var outcomes = stream.makeAsyncIterator()
            switch await outcomes.next() {
            case .answered:
                return slot.value

            case .overran:
                page.load(URLRequest(url: WebRenderer.blank))
                throw RenderError.timedOut

            case nil:
                throw RenderError.noContent
            }
        }

        func bool(_ script: String, _ arguments: [String: Any] = [:]) async throws -> Bool {
            (try await call(script, arguments)) as? Bool ?? false
        }

        func string(_ script: String, _ arguments: [String: Any] = [:]) async throws -> String? {
            (try await call(script, arguments)) as? String
        }

        func strings(_ script: String, _ arguments: [String: Any] = [:]) async throws -> [String] {
            ((try await call(script, arguments)) as? [Any])?.compactMap { $0 as? String } ?? []
        }

        func number(_ script: String, _ arguments: [String: Any] = [:]) async throws -> Int {
            let result = try await call(script, arguments)
            if let int = result as? Int { return int }
            if let double = result as? Double { return Int(double) }
            return -1
        }
    }
}
