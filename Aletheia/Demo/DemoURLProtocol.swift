//
//  DemoURLProtocol.swift
//  Aletheia
//
//  Created by Angelo Carasig on 20/10/2026.
//

#if DEBUG
    import Foundation
    import os

    final class DemoURLProtocol: URLProtocol, @unchecked Sendable {
        nonisolated(unsafe) static var store: DemoStore? = DemoStore.shared
        static let standInSuffix = ".example"
        private static let notModified = 304
        private static let robotsFile = "robots.txt"

        static let trackerHosts: Set<String> = Set(
            [
                Constants.Trackers.anilistAPI, Constants.Trackers.anilistAuthorize,
                Constants.Trackers.malAPI, Constants.Trackers.malAuthorize,
                Constants.Trackers.malToken, Constants.Trackers.mangaBakaAPI,
                Constants.Trackers.mangaBakaSettings,
            ].compactMap { $0.host() })

        private static let live = URLSession(configuration: NetworkService.requestConfiguration())
        private static let bodyChunkSize = 16_384
        private var loading: URLSessionDataTask?
        private let stopped = OSAllocatedUnfairLock(initialState: false)

        private struct Saved: Codable {
            let status: Int
            let headers: [String: String]
        }

        static func install(on configuration: URLSessionConfiguration) {
            guard store != nil else { return }
            configuration.protocolClasses =
                [DemoURLProtocol.self] + (configuration.protocolClasses ?? [])
        }

        static func key(for request: URLRequest) -> String {
            key(for: request, body: body(of: request))
        }

        static func key(for request: URLRequest, body: Data?) -> String {
            let canonicalBody = body.map {
                DemoStore.canonical(String(decoding: $0, as: UTF8.self))
            }
            return [
                request.httpMethod ?? "GET", request.url?.absoluteString ?? "", canonicalBody ?? "",
            ]
            .joined(separator: " ")
        }

        override class func canInit(with request: URLRequest) -> Bool {
            store != nil && ["http", "https"].contains(request.url?.scheme?.lowercased())
        }

        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

        override func startLoading() {
            guard let store = Self.store, let url = request.url else {
                client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
                return
            }

            if DemoMode.holds("network") { return }

            if DemoMode.offline {
                client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
                return
            }

            if let host = url.host(), Self.trackerHosts.contains(host) {
                AppLog.shared.log(
                    "demo blocked tracker request - \(host)", level: .error, category: .app)
                client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
                return
            }

            if url.host()?.hasSuffix(Self.standInSuffix) == true {
                deliver(Saved(status: 204, headers: [:]), body: Data(), for: url)
                return
            }

            let body = Self.body(of: request)
            let key = Self.key(for: request, body: body)
            switch store.mode {
            case .replay: replay(key, from: store, for: url)
            case .record: record(key, body: body, into: store)
            }
        }

        override func stopLoading() {
            stopped.withLock { $0 = true }
            loading?.cancel()
        }

        private func replay(_ key: String, from store: DemoStore, for url: URL) {
            do {
                let saved = try JSONDecoder().decode(
                    Saved.self, from: store.read("http.meta", key: key))
                deliver(saved, body: try store.read("http", key: key), for: url)
            } catch {
                if url.lastPathComponent == Self.robotsFile {
                    deliver(Saved(status: 404, headers: [:]), body: Data(), for: url)
                    return
                }

                client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            }
        }

        private func record(_ key: String, body: Data?, into store: DemoStore) {
            var outgoing = request
            outgoing.httpBody = body
            outgoing.httpBodyStream = nil
            nonisolated(unsafe) let runLoop = RunLoop.current
            loading = Self.live.dataTask(with: outgoing) { [weak self] data, response, error in
                runLoop.perform { [weak self] in
                    guard let self, !self.stopped.withLock({ $0 }) else { return }
                    guard let response = response as? HTTPURLResponse, let data,
                        let url = response.url
                    else {
                        self.client?.urlProtocol(
                            self, didFailWithError: error ?? URLError(.badServerResponse))
                        return
                    }
                    let dropped: Set<String> = [
                        "content-encoding", "content-length", "transfer-encoding", "set-cookie",
                    ]
                    let headers = response.allHeaderFields.reduce(into: [String: String]()) {
                        if let name = $1.key as? String, let value = $1.value as? String,
                            !dropped.contains(name.lowercased())
                        {
                            $0[name] = value
                        }
                    }
                    let saved = Saved(status: response.statusCode, headers: headers)
                    if saved.status >= 400 || saved.status == Self.notModified {
                        AppLog.shared.log(
                            "demo record status \(saved.status) - \(key)", level: .error,
                            category: .app)
                    } else {
                        do {
                            try store.write(JSONEncoder().encode(saved), "http.meta", key: key)
                            try store.write(data, "http", key: key)
                        } catch {
                            AppLog.shared.log(
                                "demo record write failed - \(key)", level: .error, category: .app)
                        }
                    }
                    self.deliver(saved, body: data, for: url)
                }
            }
            loading?.resume()
        }

        private func deliver(_ saved: Saved, body: Data, for url: URL) {
            guard
                let response = HTTPURLResponse(
                    url: url, statusCode: saved.status, httpVersion: "HTTP/1.1",
                    headerFields: saved.headers)
            else {
                client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
                return
            }
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: body)
            client?.urlProtocolDidFinishLoading(self)
        }

        static func body(of request: URLRequest) -> Data? {
            if let body = request.httpBody { return body }
            guard let stream = request.httpBodyStream else { return nil }
            stream.open()
            defer { stream.close() }
            var data = Data()
            var buffer = [UInt8](repeating: 0, count: bodyChunkSize)
            while stream.hasBytesAvailable {
                let read = stream.read(&buffer, maxLength: buffer.count)
                guard read > 0 else { break }
                data.append(buffer, count: read)
            }
            return data
        }
    }
#endif
