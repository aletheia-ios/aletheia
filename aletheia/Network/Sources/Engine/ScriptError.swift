//
//  ScriptError.swift
//  aletheia
//
//  Created by Angelo Carasig on 5/9/2026.
//

import Foundation

enum ScriptError: DescribableError {
    case timedOut
    case forbiddenHost(String)
    case missingExport(String)
    case badResult
    case settingsIncomplete([SourceSetting])
    case contractUnsupported(ContractVersion)
    case outdated(String)
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .timedOut: "Source Timed Out"
        case .forbiddenHost: "Blocked Request"
        case .missingExport, .badResult, .failed: "Source Unavailable"
        case .settingsIncomplete: "Source Needs Setting Up"
        case .contractUnsupported: "Aletheia Needs Updating"
        case .outdated: "Source Needs Updating"
        }
    }

    var failureReason: String? {
        switch self {
        case .timedOut:
            "It took too long to answer and was stopped."
        case .forbiddenHost(let host):
            "It tried to contact \(host), which it didn't declare."
        case .missingExport(let name):
            "It doesn't provide \(name)."
        case .badResult:
            "It returned something unexpected."
        case .settingsIncomplete(let settings):
            "Fill in \(settings.map(\.name).joined(separator: ", ")) first."
        case .contractUnsupported:
            "It was built for a newer version of Aletheia."
        case .outdated(let message):
            "The site changed in a way this version can't handle. \(message)"
        case .failed(let message):
            message
        }
    }

    var isRetryable: Bool {
        switch self {
        case .timedOut, .failed: true
        case .forbiddenHost, .missingExport, .badResult, .settingsIncomplete,
            .contractUnsupported, .outdated:
            false
        }
    }
}

enum ScriptCodec {
    static func error(code: String?, message: String, status: Int?, url: URL?) -> Error {
        switch code {
        case "cancelled": CancellationError()
        case "noPages": SourceError.noPages
        case "notFound": SourceError.notFound
        case "parse": URLError(.cannotParseResponse)
        case "outdated": ScriptError.outdated(message)
        case "offline": NetworkError.offline
        case "timedOut": NetworkError.timeout
        case "network": ScriptError.failed(message)
        case "badResponse":
            NetworkError.badResponse(
                status: status ?? 0,
                response: HTTPURLResponse(
                    url: url ?? URL(string: "https://invalid")!,
                    statusCode: status ?? 0,
                    httpVersion: nil,
                    headerFields: nil
                )!
            )
        default: ScriptError.failed(message)
        }
    }
}
