//
//  ScriptBridge.swift
//  Aletheia
//
//  Created by Angelo Carasig on 5/9/2026.
//

import Foundation
import JavaScriptCore
import SwiftSoup
import Synchronization

final class ScriptBridge: @unchecked Sendable {
    typealias Perform = @Sendable (URLRequest) async throws -> (Data, HTTPURLResponse)

    private static func code(for error: Error) -> String {
        switch error {
        case NetworkError.offline: "offline"
        case NetworkError.timeout: "timedOut"
        default: "network"
        }
    }

    private let slug: String
    private let hosts: [String]
    private let headers: [String: String]
    private let network: NetworkConfiguration
    private let limiter: RateLimiter?
    private let log: AppLog

    private let authenticated: Mutex<Perform?> = Mutex(nil)

    private let handles = HTMLHandles()
    private let flight = Mutex(Flight())

    private struct Flight {
        var running: [UUID: Task<Void, Never>] = [:]
        var settled: Set<UUID> = []
    }

    init(
        slug: String,
        hosts: [String],
        headers: [String: String] = [:],
        rateLimit: RateLimit?,
        network: NetworkConfiguration,
        log: AppLog = .shared
    ) {
        self.slug = slug
        self.hosts = hosts
        self.headers = headers
        self.network = network
        self.limiter = rateLimit.map { RateLimiter(limit: $0) }
        self.log = log
    }

    func route(through perform: @escaping Perform) {
        authenticated.withLock { $0 = perform }
    }

    func quiesce() {
        let running = flight.withLock { flight -> [Task<Void, Never>] in
            let values = Array(flight.running.values)
            flight.running.removeAll()
            flight.settled.removeAll()
            return values
        }

        for task in running {
            task.cancel()
        }
        handles.releaseAll()
    }

    func install(into context: JSContext, queue: DispatchQueue) {
        let host = JSValue(newObjectIn: context)!
        host.setObject(fetch(in: context, queue: queue), forKeyedSubscript: "fetch" as NSString)
        host.setObject(html(in: context), forKeyedSubscript: "html" as NSString)
        context.setObject(host, forKeyedSubscript: "__host" as NSString)
    }
}

extension ScriptBridge {
    private func fetch(in context: JSContext, queue: DispatchQueue) -> JSValue {
        let block: @convention(block) (JSValue) -> JSValue? = { [self, weak context] descriptor in
            guard let context, let deferred = Deferred(in: context) else { return nil }

            let request: HostRequest
            do {
                request = try HostRequest(descriptor)
            } catch {
                log.log(
                    "[\(slug)] script request invalid - no url", level: .debug,
                    category: .sources)
                deferred.reject(code: "parse", message: "bad request", queue: queue)
                return deferred.promise
            }

            guard let url = URL(string: request.url), let host = url.host() else {
                deferred.reject(code: "parse", message: "bad url", queue: queue)
                return deferred.promise
            }

            guard allows(host) else {
                log.log(
                    "[\(slug)] refused a request to \(host) - not in its declared hosts",
                    level: .debug, category: .sources)
                deferred.reject(code: "forbiddenHost", message: host, queue: queue)
                return deferred.promise
            }

            let id = UUID()
            let work = Task { [self] in
                defer { self.settled(id) }
                do {
                    let response = try await self.send(request, to: url)
                    deferred.resolve(response, queue: queue)
                } catch is CancellationError {
                    deferred.reject(code: "cancelled", message: "cancelled", queue: queue)
                } catch let error as NetworkError where error.isCancellation {
                    deferred.reject(code: "cancelled", message: "cancelled", queue: queue)
                } catch {
                    let failure = Failure(error, fallback: "Couldn't Reach the Server")
                    deferred.reject(
                        code: Self.code(for: error), message: failure.sentence, queue: queue)
                }
            }
            register(work, as: id)

            return deferred.promise
        }

        return JSValue(object: block, in: context)
    }

    private func register(_ work: Task<Void, Never>, as id: UUID) {
        flight.withLock { flight in
            guard flight.settled.remove(id) == nil else { return }
            flight.running[id] = work
        }
    }

    private func settled(_ id: UUID) {
        flight.withLock { flight in
            guard flight.running.removeValue(forKey: id) == nil else { return }
            flight.settled.insert(id)
        }
    }

    private func allows(_ host: String) -> Bool {
        SourceDescriptor.declares(host, in: hosts)
    }

    private func send(_ request: HostRequest, to url: URL) async throws -> HostResponse {
        var outgoing = URLRequest(url: url)
        outgoing.httpMethod = request.method ?? "GET"

        for (key, value) in headers {
            outgoing.setValue(value, forHTTPHeaderField: key)
        }

        let owned: Set<String> = ["user-agent", "accept-encoding", "content-length"]
        for (key, value) in request.headers ?? [:] where !owned.contains(key.lowercased()) {
            outgoing.setValue(value, forHTTPHeaderField: key)
        }
        if let body = request.body {
            outgoing.httpBody = Data(body.utf8)
        }
        if outgoing.value(forHTTPHeaderField: "User-Agent") == nil {
            outgoing.setValue(Constants.Network.userAgent, forHTTPHeaderField: "User-Agent")
        }

        await limiter?.acquire()

        let credentialed = request.credentials != "omit"
        let perform = authenticated.withLock { $0 }
        let (data, response) =
            credentialed && perform != nil
            ? try await perform!(outgoing)
            : try await network.send(outgoing)

        return HostResponse(
            status: response.statusCode,
            headers: response.allHeaderFields.reduce(into: [String: String]()) { out, pair in
                if let key = pair.key as? String, let value = pair.value as? String {
                    out[key] = value
                }
            },
            url: (response.url ?? url).absoluteString,
            text: HostResponse.text(from: data, response: response)
        )
    }
}

extension ScriptBridge {
    private func html(in context: JSContext) -> JSValue {
        let html = JSValue(newObjectIn: context)!

        let parse: @convention(block) (String) -> Int = { [handles] text in
            handles.parse(text)
        }
        let select: @convention(block) (Int, String) -> [Int] = { [handles] handle, selector in
            handles.select(handle, selector)
        }
        let attr: @convention(block) (Int, String) -> String = { [handles] handle, name in
            handles.attr(handle, name)
        }
        let text: @convention(block) (Int) -> String = { [handles] handle in
            handles.text(handle)
        }
        let ownText: @convention(block) (Int) -> String = { [handles] handle in
            handles.ownText(handle)
        }
        let wholeText: @convention(block) (Int) -> String = { [handles] handle in
            handles.wholeText(handle)
        }
        let data: @convention(block) (Int) -> String = { [handles] handle in
            handles.data(handle)
        }
        let className: @convention(block) (Int) -> String = { [handles] handle in
            handles.className(handle)
        }
        let tagName: @convention(block) (Int) -> String = { [handles] handle in
            handles.tagName(handle)
        }
        let childNodes: @convention(block) (Int) -> [[String: Any]] = { [handles] handle in
            handles.childNodes(handle)
        }
        let parent: @convention(block) (Int) -> Any? = { [handles] handle in
            handles.parent(handle)
        }
        let markdown: @convention(block) (String) -> String = { fragment in
            HTMLMarkdown.from(fragment)
        }

        html.setObject(parse, forKeyedSubscript: "parse" as NSString)
        html.setObject(select, forKeyedSubscript: "select" as NSString)
        html.setObject(attr, forKeyedSubscript: "attr" as NSString)
        html.setObject(text, forKeyedSubscript: "text" as NSString)
        html.setObject(ownText, forKeyedSubscript: "ownText" as NSString)
        html.setObject(wholeText, forKeyedSubscript: "wholeText" as NSString)
        html.setObject(data, forKeyedSubscript: "data" as NSString)
        html.setObject(className, forKeyedSubscript: "className" as NSString)
        html.setObject(tagName, forKeyedSubscript: "tagName" as NSString)
        html.setObject(childNodes, forKeyedSubscript: "childNodes" as NSString)
        html.setObject(parent, forKeyedSubscript: "parent" as NSString)
        html.setObject(markdown, forKeyedSubscript: "markdown" as NSString)

        return html
    }
}

private final class Deferred: @unchecked Sendable {
    let promise: JSValue
    private let resolve: JSValue
    private let reject: JSValue

    init?(in context: JSContext) {
        guard
            let maker = context.evaluateScript(
                """
                (function () {
                    var handles = {};
                    handles.promise = new Promise(function (resolve, reject) {
                        handles.resolve = resolve;
                        handles.reject = reject;
                    });
                    return handles;
                })
                """),
            let handles = maker.call(withArguments: []),
            let promise = handles.objectForKeyedSubscript("promise"),
            let resolve = handles.objectForKeyedSubscript("resolve"),
            let reject = handles.objectForKeyedSubscript("reject")
        else { return nil }

        self.promise = promise
        self.resolve = resolve
        self.reject = reject
    }

    func resolve(_ response: HostResponse, queue: DispatchQueue) {
        queue.async { [self] in
            resolve.call(withArguments: [response.payload])
        }
    }

    func reject(code: String, message: String, queue: DispatchQueue) {
        queue.async { [self] in
            let error = JSValue(newErrorFromMessage: message, in: reject.context)!
            error.setObject(code, forKeyedSubscript: "code" as NSString)
            reject.call(withArguments: [error])
        }
    }
}
