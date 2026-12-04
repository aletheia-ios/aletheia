//
//  HeldURLProtocol.swift
//  Tests
//
//  Created by Angelo Carasig on 3/12/2026.
//

import Foundation

final class HeldURLProtocol: URLProtocol, @unchecked Sendable {
    static let (started, startedInput) = AsyncStream.makeStream(of: URL.self)
    static let (stopped, stoppedInput) = AsyncStream.makeStream(of: URL.self)

    override class func canInit(with request: URLRequest) -> Bool { true }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        if let url = request.url {
            Self.startedInput.yield(url)
        }
    }

    override func stopLoading() {
        if let url = request.url {
            Self.stoppedInput.yield(url)
        }
    }
}
