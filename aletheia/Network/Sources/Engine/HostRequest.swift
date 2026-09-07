//
//  HostRequest.swift
//  aletheia
//
//  Created by Angelo Carasig on 5/9/2026.
//

import Foundation
import JavaScriptCore

struct HostRequest {
    let url: String
    let method: String?
    let headers: [String: String]?
    let body: String?
    let credentials: String?

    init(_ value: JSValue) throws {
        guard let url = value.objectForKeyedSubscript("url")?.toString(), !url.isEmpty else {
            throw ScriptError.badResult("request has no url")
        }
        self.url = url
        self.method = value.objectForKeyedSubscript("method")?.toStringOrNil()
        self.body = value.objectForKeyedSubscript("body")?.toStringOrNil()
        self.credentials = value.objectForKeyedSubscript("credentials")?.toStringOrNil()
        self.headers =
            value.objectForKeyedSubscript("headers")?.toDictionary() as? [String: String]
    }
}

struct HostResponse {
    let status: Int
    let headers: [String: String]
    let url: String
    let text: String

    var payload: [String: Any] {
        ["status": status, "headers": headers, "url": url, "text": text]
    }

    struct Encoded: Encodable {
        let status: Int
        let headers: [String: String]
        let url: String
        let text: String
    }

    var encodable: Encoded {
        Encoded(status: status, headers: headers, url: url, text: text)
    }

    static func text(from data: Data, response: HTTPURLResponse) -> String {
        if let name = response.textEncodingName {
            let cf = CFStringConvertIANACharSetNameToEncoding(name as CFString)
            if cf != kCFStringEncodingInvalidId {
                let encoding = String.Encoding(
                    rawValue: CFStringConvertEncodingToNSStringEncoding(cf))
                if let text = String(data: data, encoding: encoding) { return text }
            }
        }
        return String(decoding: data, as: UTF8.self)
    }
}

extension JSValue {
    fileprivate func toStringOrNil() -> String? {
        guard !isUndefined, !isNull else { return nil }
        return toString()
    }
}
