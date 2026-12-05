//
//  AppLog+Message.swift
//  Aletheia
//
//  Created by Angelo Carasig on 19/9/2026.
//

import BackgroundTasks
import CoreML
import Foundation
import Kingfisher
import Synchronization

extension AppLog {
    struct Message: ExpressibleByStringLiteral, ExpressibleByStringInterpolation, Sendable {
        let value: String
        let failureLevel: Level?
        let cancelled: Bool

        init(stringLiteral value: String) {
            self.value = Self.clean(value)
            failureLevel = nil
            cancelled = false
        }

        init(stringInterpolation: StringInterpolation) {
            value = Self.clean(stringInterpolation.value)
            failureLevel = stringInterpolation.failureLevel
            cancelled = stringInterpolation.cancelled
        }

        struct StringInterpolation: StringInterpolationProtocol {
            var value = ""
            var failureLevel: Level?
            var cancelled = false

            init(literalCapacity: Int, interpolationCount: Int) {
                value.reserveCapacity(literalCapacity)
            }

            mutating func appendLiteral(_ literal: String) { value += literal }

            mutating func appendInterpolation<T>(_ item: T) {
                if let error = item as? Error {
                    value += AppLog.describe(error)
                    failureLevel = AppLog.level(for: error)
                    cancelled = cancelled || Failure.isCancellation(error)
                } else if let url = item as? URL {
                    value += url.isFileURL ? "[file]" : (url.host() ?? "[url]")
                } else {
                    value += String(describing: item)
                }
            }
        }

        private static func clean(_ value: String) -> String {
            let scalars = value.unicodeScalars.map { scalar in
                CharacterSet.controlCharacters.contains(scalar) ? " " : String(scalar)
            }
            return String(scalars.joined().prefix(2_048))
        }
    }

    nonisolated static func describe(_ error: Error) -> String {
        switch error {
        case let network as NetworkError:
            switch network {
            case .cancelled: return "network cancelled"
            case .offline: return "network offline"
            case .timeout: return "network timed out"
            case .badResponse(let status, _): return "http \(status)"
            case .encoding: return "request encoding failed"
            case .decoding: return "response decoding failed"
            case .failed(let underlying): return "url error \(underlying.code.rawValue)"
            }
        case let tracker as TrackerError:
            switch tracker {
            case .notConfigured: return "tracker not configured"
            case .signedOut: return "tracker signed out"
            case .reauthenticationRequired: return "tracker reauthentication required"
            case .throttled: return "tracker throttled"
            case .cancelled: return "tracker cancelled"
            case .rejected: return "tracker rejected request"
            case .notFound: return "tracker entry missing"
            case .unavailable: return "tracker unavailable"
            case .offline: return "tracker offline"
            }
        case let script as ScriptError:
            switch script {
            case .timedOut: return "script timed out"
            case .forbiddenHost: return "script host forbidden"
            case .missingExport: return "script export missing"
            case .badResult: return "script result invalid"
            case .settingsIncomplete: return "script settings incomplete"
            case .contractUnsupported(let version): return "script contract \(version) unsupported"
            case .outdated: return "script outdated"
            case .failed: return "script failed"
            }
        case let capture as CaptureFailure:
            switch capture {
            case .timedOut: return "verification timed out"
            case .cancelled: return "verification cancelled"
            }
        case let model as ModelError:
            return describeModel(model)
        case let translation as TranslationError:
            return "translation \(translation)"
        case let coreML as MLModelError:
            return "core ml error \(coreML.code.rawValue)\(underlyingCodes(coreML as NSError))"
        case let image as KingfisherError:
            return describeImage(image)
        case let url as URLError:
            return "url error \(url.code.rawValue)"
        case is DecodingError: return "response decoding failed"
        case is EncodingError: return "encoding failed"
        default:
            let bridged = error as NSError
            return "\(String(reflecting: type(of: error))) code \(bridged.code)"
        }
    }

    private nonisolated static func underlyingCodes(_ error: NSError) -> String {
        var codes: [String] = []
        var next = error.userInfo[NSUnderlyingErrorKey] as? NSError
        while let current = next, codes.count < 3 {
            codes.append("\(current.domain) \(current.code)")
            next = current.userInfo[NSUnderlyingErrorKey] as? NSError
        }
        return codes.isEmpty ? "" : " (\(codes.joined(separator: ", ")))"
    }

    private nonisolated static func describeImage(_ error: KingfisherError) -> String {
        switch error {
        case .responseError(.invalidHTTPStatusCode(let response)): "http \(response.statusCode)"
        case .responseError(.URLSessionError(let underlying)): describe(underlying)
        case .responseError: "image response error \(error.errorCode)"
        case .requestError: "image request error \(error.errorCode)"
        case .cacheError: "image cache error \(error.errorCode)"
        case .processorError: "image processing failed"
        case .imageSettingError: "image setting error \(error.errorCode)"
        }
    }

    private nonisolated static func describeModel(_ error: ModelError) -> String {
        func size(_ bytes: Int64) -> String { bytes.formatted(.byteCount(style: .file)) }
        switch error {
        case .unavailable: return "no model downloaded"
        case .unsupportedContract(let found): return "contract \(found ?? "missing")"
        case .sideFile(let name, let reason): return "\(name) \(reason)"
        case .malformed(let reason): return reason
        case .notEnoughSpace(let needed, let free):
            return "needs \(size(needed)), \(size(free)) free"
        case .download(let file, let done, let total, let underlying):
            return "\(file) at \(size(done)) of \(size(total)), \(describe(underlying))"
        case .compile(let underlying): return "compile, \(describe(underlying))"
        case .load(let underlying): return "load, \(describe(underlying))"
        }
    }

    nonisolated static func level(for error: Error) -> Level {
        if error is BGTaskScheduler.Error { return .info }
        if let image = error as? KingfisherError {
            switch image {
            case .responseError(.URLSessionError(let underlying)): return level(for: underlying)
            case .responseError: return .warning
            default: return .error
            }
        }
        if let model = error as? ModelError {
            switch model {
            case .download(_, _, _, let underlying): return level(for: underlying)
            case .unavailable, .unsupportedContract, .notEnoughSpace: return .warning
            default: return .error
            }
        }
        if error is PackageError || error is SourceLists.ListError
            || error is SourceInstaller.InstallError
        {
            return .warning
        }
        if error is CaptureFailure { return .warning }
        if let translation = error as? TranslationError {
            switch translation {
            case .offline, .throttled, .quotaExhausted, .tooLong, .unreadable, .outsidePanel:
                return .warning
            default: return .error
            }
        }
        if error is URLError || error is TrackerError || error is SourceError { return .warning }
        if let network = error as? NetworkError {
            if case .encoding = network { return .error }
            return .warning
        }
        if let script = error as? ScriptError {
            switch script {
            case .timedOut, .settingsIncomplete, .contractUnsupported, .outdated: return .warning
            default: return .error
            }
        }
        if let cocoa = error as? CocoaError {
            switch cocoa.code {
            case .fileWriteOutOfSpace, .fileWriteNoPermission, .fileReadNoPermission,
                .fileReadNoSuchFile:
                return .warning
            default: break
            }
        }
        return .error
    }

    final class Failures: Sendable {
        private let total = Mutex(0)
        private let limit = 10

        var count: Int { total.withLock { $0 } }

        func record(
            _ message: Message, level: Level = .error, category: Category, log: AppLog = .shared
        ) {
            guard !message.cancelled else { return }
            let count = total.withLock { count in
                count += 1
                return count
            }
            if count <= limit { log.log(message, level: level, category: category) }
        }

        func finish(category: Category, log: AppLog = .shared) {
            if count > limit {
                log.log("\(count - limit) more failures not logged", category: category)
            }
        }
    }
}
