//
//  NetworkService.swift
//  Aletheia
//
//  Created by Angelo Carasig on 4/8/2026.
//

import Foundation

protocol NetworkConfiguration: Sendable {
    func get<Model: Decodable>(url: URL, headers: [String: String]?) async throws -> Model
    func get(url: URL, headers: [String: String]?) async throws -> Data
    func post<Request: Encodable, Response: Decodable>(
        url: URL, body: Request, headers: [String: String]?
    ) async throws -> Response

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse)

    func download(
        url: URL, to file: URL, progress: @escaping @Sendable (Int64) -> Void
    ) async throws
}

extension NetworkConfiguration {
    func download(
        url: URL, to file: URL, progress: @escaping @Sendable (Int64) -> Void
    ) async throws {
        let data = try await get(url: url, headers: nil)
        try data.write(to: file)
        progress(Int64(data.count))
    }

    func get<Model: Decodable>(url: URL) async throws -> Model {
        try await get(url: url, headers: nil)
    }

    func get(url: URL) async throws -> Data {
        try await get(url: url, headers: nil)
    }

    func post<Request: Encodable, Response: Decodable>(url: URL, body: Request) async throws
        -> Response
    {
        try await post(url: url, body: body, headers: nil)
    }
}

final class NetworkService: NetworkConfiguration {
    private let decoder: JSONDecoder
    private let session: URLSession
    private let transfers: URLSession
    private let gate: HostGate

    static func requestConfiguration() -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = Constants.Network.timeout
        configuration.timeoutIntervalForResource = Constants.Network.resourceTimeout
        configuration.httpMaximumConnectionsPerHost = Constants.Network.connectionsPerHost

        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.httpCookieStorage = nil
        return configuration
    }

    init(gate: HostGate = HostGate()) {
        self.gate = gate

        let configuration = Self.requestConfiguration()
        #if DEBUG
            DemoURLProtocol.install(on: configuration)
        #endif
        self.session = URLSession(configuration: configuration)

        let transfer = URLSessionConfiguration.default
        transfer.timeoutIntervalForRequest = Constants.Network.timeout
        transfer.timeoutIntervalForResource = Constants.Network.transferTimeout
        transfer.httpShouldSetCookies = false
        transfer.httpCookieAcceptPolicy = .never
        transfer.httpCookieStorage = nil
        transfer.urlCache = nil
        #if DEBUG
            DemoURLProtocol.install(on: transfer)
        #endif
        self.transfers = URLSession(configuration: transfer)

        self.decoder = JSONDecoder()
        self.decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let dateString = try container.decode(String.self)

            let formatters = [
                NetworkService.isoDateFormatter(),
                NetworkService.millisecondDateFormatter(),
            ]

            for formatter in formatters {
                if let date = formatter.date(from: dateString) {
                    return date
                }
            }

            throw DecodingError.dataCorruptedError(
                in: container, debugDescription: "Cannot decode date string: \(dateString)")
        }
    }

    func get<Model: Decodable>(url: URL, headers: [String: String]?) async throws -> Model {
        let data: Data
        let response: URLResponse

        do {
            (data, response) = try await makeRequest(
                url: url, method: "GET", body: nil, headers: headers)
            try handleResponse(response)
        } catch is CancellationError {
            throw CancellationError()
        } catch let urlError as URLError where urlError.code == .cancelled {
            throw NetworkError.cancelled
        } catch let error as NetworkError {
            throw error
        } catch {
            throw NetworkError.failed(error as? URLError ?? URLError(.unknown))
        }

        do {
            return try decoder.decode(Model.self, from: data)
        } catch let decodingError as DecodingError {
            throw NetworkError.decoding(type: String(describing: Model.self), error: decodingError)
        }
    }

    func get(url: URL, headers: [String: String]? = nil) async throws -> Data {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        request.httpMethod = "GET"

        if let headers = headers {
            for (key, value) in headers {
                request.setValue(value, forHTTPHeaderField: key)
            }
        }

        let (data, response) = try await perform(request)
        try handleResponse(response)

        return data
    }

    func post<Request: Encodable, Response: Decodable>(
        url: URL, body: Request, headers: [String: String]? = nil
    ) async throws -> Response {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        if let headers = headers {
            for (key, value) in headers {
                request.setValue(value, forHTTPHeaderField: key)
            }
        }

        do {
            let encoder = JSONEncoder()
            request.httpBody = try encoder.encode(body)
        } catch {
            throw NetworkError.encoding(error)
        }

        let (data, response) = try await perform(request)
        try handleResponse(response)

        do {
            return try decoder.decode(Response.self, from: data)
        } catch let decodingError as DecodingError {
            throw NetworkError.decoding(
                type: String(describing: Response.self), error: decodingError)
        }
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await perform(request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw NetworkError.failed(URLError(.badServerResponse))
        }
        return (data, httpResponse)
    }

    private func makeRequest(url: URL, method: String, body: Data?, headers: [String: String]?)
        async throws -> (Data, URLResponse)
    {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        if let headers = headers {
            for (key, value) in headers {
                request.setValue(value, forHTTPHeaderField: key)
            }
        }

        if let body = body {
            request.httpBody = body
        }

        return try await perform(request)
    }

    func download(
        url: URL, to file: URL, progress: @escaping @Sendable (Int64) -> Void
    ) async throws {
        let existing = (try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        if existing > 0 {
            request.setValue("bytes=\(existing)-", forHTTPHeaderField: "Range")
        }
        try await gate.execute(host: url.host()) { [transfers, request] in
            do {
                try await FileTransfer(file: file, offset: Int64(existing), progress: progress)
                    .run(request, in: transfers)
            } catch {
                throw Self.mapped(error)
            }
        }
    }

    private func perform(_ request: URLRequest) async throws -> (Data, URLResponse) {
        try await gate.execute(host: request.url?.host()) { [session] in
            do {
                return try await session.data(for: request)
            } catch {
                throw Self.mapped(error)
            }
        }
    }

    private static func mapped(_ error: Error) -> Error {
        switch error {
        case let networkError as NetworkError:
            return networkError
        case let urlError as URLError:
            switch urlError.code {
            case .cancelled: return NetworkError.cancelled
            case .notConnectedToInternet: return NetworkError.offline
            case .timedOut: return NetworkError.timeout
            default: return NetworkError.failed(urlError)
            }
        case is CancellationError:
            return NetworkError.cancelled
        default:
            return NetworkError.failed(URLError(.unknown))
        }
    }

    private func handleResponse(_ response: URLResponse) throws {
        guard let httpResponse = response as? HTTPURLResponse else { return }

        guard (200...299).contains(httpResponse.statusCode) else {
            throw NetworkError.badResponse(status: httpResponse.statusCode, response: httpResponse)
        }
    }

    static func isoDateFormatter() -> DateFormatter {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ssZZZZZ"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter
    }

    static func millisecondDateFormatter() -> DateFormatter {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSS'Z'"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter
    }
}

private final class FileTransfer: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private let file: URL
    private let progress: @Sendable (Int64) -> Void
    private var written: Int64
    private var handle: FileHandle?
    private var failure: Error?
    private var continuation: CheckedContinuation<Void, Error>?

    init(file: URL, offset: Int64, progress: @escaping @Sendable (Int64) -> Void) {
        self.file = file
        self.written = offset
        self.progress = progress
    }

    func run(_ request: URLRequest, in session: URLSession) async throws {
        let task = session.dataTask(with: request)
        task.delegate = self
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                self.continuation = continuation
                task.resume()
            }
        } onCancel: {
            task.cancel()
        }
    }

    func urlSession(
        _ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse
    ) async -> URLSession.ResponseDisposition {
        guard let http = response as? HTTPURLResponse else {
            failure = NetworkError.failed(URLError(.badServerResponse))
            return .cancel
        }
        do {
            switch http.statusCode {
            case 206:
                handle = try FileHandle(forWritingTo: file)
                try handle?.seekToEnd()
            case 200:
                FileManager.default.createFile(
                    atPath: file.path(percentEncoded: false), contents: nil)
                handle = try FileHandle(forWritingTo: file)
                written = 0
            default:
                failure = NetworkError.badResponse(status: http.statusCode, response: http)
                return .cancel
            }
        } catch {
            failure = error
            return .cancel
        }
        return .allow
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        do {
            try handle?.write(contentsOf: data)
            written += Int64(data.count)
            progress(written)
        } catch {
            failure = error
            dataTask.cancel()
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?)
    {
        try? handle?.close()
        handle = nil
        if let failure = failure ?? error {
            continuation?.resume(throwing: failure)
        } else {
            continuation?.resume()
        }
        continuation = nil
    }
}
