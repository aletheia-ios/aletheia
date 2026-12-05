//
//  ScriptEngine.swift
//  Aletheia
//
//  Created by Angelo Carasig on 5/9/2026.
//

import Foundation
import JavaScriptCore
import Synchronization

actor ScriptEngine {
    private let slug: String
    private let script: String
    private let bridge: ScriptBridge
    private let log: AppLog
    private let queue: DispatchSerialQueue

    nonisolated var unownedExecutor: UnownedSerialExecutor {
        queue.asUnownedSerialExecutor()
    }

    private var machine: JSVirtualMachine?
    private var context: JSContext?
    private var active = 0
    private var idle: Task<Void, Never>?

    static let deadline: Duration = .seconds(30)
    static let idleRelease: Duration = .seconds(60)

    init(slug: String, script: String, bridge: ScriptBridge, log: AppLog = .shared) {
        self.slug = slug
        self.script = script
        self.bridge = bridge
        self.log = log
        self.queue = DispatchSerialQueue(label: "moe.aletheia.source.\(slug)")
    }

    nonisolated func call<Result: Decodable>(
        _ export: String,
        arguments: [any Encodable],
        settings: SourceSettingValues,
        as type: Result.Type = Result.self
    ) async throws -> Result {
        let argsJSON = try ScriptEngine.encode(arguments)
        let settingsJSON = String(
            decoding: try ScriptEngine.encoder.encode(settings), as: UTF8.self)

        let live: @Sendable () async throws -> String = {
            try await self.deadlined {
                try await self.run(export, arguments: argsJSON, settings: settingsJSON)
            }
        }

        #if DEBUG
            if let demo = DemoScripts.shared {
                let key = DemoScripts.key(slug: slug, export: export, arguments: argsJSON)
                return try decode(try await demo.payload(key: key, live: live), as: Result.self)
            }
        #endif

        return try decode(try await live(), as: Result.self)
    }

    nonisolated func exports() async throws -> Set<String> {
        try await deadlined { try await self.readExports() }
    }

    func discard() {
        context = nil
        machine = nil
        bridge.quiesce()
    }
}

extension ScriptEngine {
    private struct Overran: Error {}

    private nonisolated func deadlined<T: Sendable>(
        _ work: @escaping @Sendable () async throws -> T
    ) async throws -> T {
        try await withThrowingTaskGroup(of: T.self) { group in
            group.addTask { try await work() }
            group.addTask {
                let started = ContinuousClock.now
                let capturing = AuthInterlude.elapsed
                while true {
                    let waited = ContinuousClock.now - started
                    let paused = AuthInterlude.elapsed - capturing
                    let remaining = ScriptEngine.deadline - (waited - paused)
                    if remaining <= .zero { throw Overran() }

                    try await Task.sleep(for: remaining)
                }
            }

            defer { group.cancelAll() }

            do {
                return try await group.next()!
            } catch is Overran {
                log.log(
                    "[\(slug)] script exceeded its deadline - discarding", level: .debug,
                    category: .sources)
                Task { await self.discard() }
                throw ScriptError.timedOut
            }
        }
    }

    private func readExports() throws -> Set<String> {
        let context = try prepared()
        let names =
            context.evaluateScript("Object.keys(globalThis.__source || {})")?
            .toArray() as? [String] ?? []
        return Set(names)
    }

    private func run(
        _ export: String,
        arguments argsJSON: String,
        settings settingsJSON: String
    ) async throws -> String {
        began()
        defer { ended() }

        let box = Resumption()

        do {
            let context = try prepared()
            guard
                let invoke = context.objectForKeyedSubscript("__invoke"),
                let promise = invoke.call(withArguments: [export, argsJSON, settingsJSON])
            else { throw ScriptError.missingExport(export) }

            settle(promise, into: box, in: context)
        } catch {
            box.finish(.failure(error))
        }

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { box.attach($0) }
        } onCancel: {
            box.finish(.failure(CancellationError()))
        }
    }

    private func began() {
        active += 1
        idle?.cancel()
        idle = nil
    }

    private func ended() {
        active -= 1
        guard active == 0 else { return }

        bridge.quiesce()
        idle = Task { [weak self] in
            try? await Task.sleep(for: ScriptEngine.idleRelease)
            guard !Task.isCancelled else { return }
            await self?.discard()
        }
    }
}

extension ScriptEngine {
    private static let decoder = JSONDecoder()
    private static let encoder = JSONEncoder()

    private static let prelude = """
        globalThis.__invoke = function (name, argsJSON, settingsJSON) {
            var fn = globalThis.__source && globalThis.__source[name];
            if (typeof fn !== "function") {
                return Promise.resolve(JSON.stringify({ ok: false, code: "missingExport", message: name }));
            }
            return Promise.resolve()
                .then(function () {
                    var args = JSON.parse(argsJSON);
                    args.push({ settings: JSON.parse(settingsJSON) });
                    return fn.apply(globalThis.__source, args);
                })
                .then(function (value) {
                    return JSON.stringify({ ok: true, value: value === undefined ? null : value });
                })
                .catch(function (error) {
                    return JSON.stringify({
                        ok: false,
                        code: error && error.code,
                        status: error && error.status,
                        message: String((error && error.message) || error)
                    });
                });
        };
        """

    private func prepared() throws -> JSContext {
        if let context { return context }

        let machine = JSVirtualMachine()!
        let context = JSContext(virtualMachine: machine)!
        context.name = slug

        context.exceptionHandler = { [log, slug] _, _ in
            log.log(
                "[\(slug)] uncaught script exception", level: .debug,
                category: .sources)
        }

        install(console: context)
        bridge.install(into: context, queue: queue)
        context.evaluateScript(ScriptEngine.prelude)
        context.evaluateScript(script)

        guard context.objectForKeyedSubscript("__source")?.isObject == true else {
            log.log(
                "[\(slug)] script bundle invalid - no __source object", level: .debug,
                category: .sources)
            throw ScriptError.badResult
        }

        self.machine = machine
        self.context = context
        return context
    }

    private func install(console context: JSContext) {
        let console = JSValue(newObjectIn: context)!
        for name in ["log", "info", "debug", "warn", "error"] {
            let write: @convention(block) (JSValue) -> Void = { _ in }
            console.setObject(write, forKeyedSubscript: name as NSString)
        }
        context.setObject(console, forKeyedSubscript: "console" as NSString)
    }

    private func settle(_ promise: JSValue, into box: Resumption, in context: JSContext) {
        let fulfilled: @convention(block) (JSValue) -> Void = { [log, slug] value in
            guard let text = value.toString() else {
                log.log(
                    "[\(slug)] script result invalid - no envelope", level: .debug,
                    category: .sources)
                box.finish(.failure(ScriptError.badResult))
                return
            }
            box.finish(.success(text))
        }
        let rejected: @convention(block) (JSValue) -> Void = { reason in
            box.finish(.failure(ScriptError.failed(reason.toString() ?? "rejected")))
        }

        promise.invokeMethod(
            "then",
            withArguments: [
                JSValue(object: fulfilled, in: context) as Any,
                JSValue(object: rejected, in: context) as Any,
            ])
    }
}

extension ScriptEngine {
    private struct Envelope<Value: Decodable>: Decodable {
        let ok: Bool
        let value: Value?
        let code: String?
        let status: Int?
        let message: String?

        var error: Error {
            if code == "missingExport" {
                return ScriptError.missingExport(message ?? "an export")
            }
            return ScriptCodec.error(
                code: code, message: message ?? "the source failed", status: status, url: nil)
        }
    }

    private nonisolated func decode<Result: Decodable>(
        _ payload: String, as type: Result.Type
    ) throws -> Result {
        let envelope: Envelope<Result>
        do {
            envelope = try ScriptEngine.decoder.decode(
                Envelope<Result>.self, from: Data(payload.utf8))
        } catch {
            log.log(
                "[\(slug)] script result invalid - \(error)", level: .debug, category: .sources)
            throw ScriptError.badResult
        }

        guard envelope.ok, let value = envelope.value else { throw envelope.error }
        return value
    }

    private static func encode(_ arguments: [any Encodable]) throws -> String {
        let parts = try arguments.map { argument -> String in
            String(decoding: try encoder.encode(AnyEncodable(argument)), as: UTF8.self)
        }
        return "[\(parts.joined(separator: ","))]"
    }
}

private struct AnyEncodable: Encodable {
    private let value: any Encodable

    init(_ value: any Encodable) {
        self.value = value
    }

    func encode(to encoder: any Encoder) throws {
        try value.encode(to: encoder)
    }
}

private final class Resumption: Sendable {
    private struct State {
        var continuation: CheckedContinuation<String, Error>?
        var pending: Result<String, Error>?
        var finished = false
    }

    private let state = Mutex(State())

    func attach(_ continuation: CheckedContinuation<String, Error>) {
        let pending = state.withLock { state -> Result<String, Error>? in
            guard let pending = state.pending else {
                state.continuation = continuation
                return nil
            }
            state.pending = nil
            return pending
        }

        if let pending { continuation.resume(with: pending) }
    }

    func finish(_ result: Result<String, Error>) {
        let waiting = state.withLock { state -> CheckedContinuation<String, Error>? in
            guard !state.finished else { return nil }
            state.finished = true

            guard let continuation = state.continuation else {
                state.pending = result
                return nil
            }
            state.continuation = nil
            return continuation
        }

        waiting?.resume(with: result)
    }
}
