//
//  Failure.swift
//  aletheia
//
//  Created by Angelo Carasig on 8/8/2026.
//

import Foundation

struct Failure: Equatable, Sendable {
    let title: String
    let message: String
    let isRetryable: Bool

    var sentence: String {
        message.isEmpty ? title : message
    }
}

extension Failure {
    init?(presenting error: Error, fallback: String = "Something Went Wrong") {
        guard !Self.isCancellation(error) else { return nil }
        self.init(error, fallback: fallback)
    }

    static func isCancellation(_ error: Error) -> Bool {
        if error is CancellationError { return true }
        if (error as? NetworkError)?.isCancellation == true { return true }
        return (error as? URLError)?.code == .cancelled
    }

    init(
        _ error: Error, fallback: String = "Something Went Wrong",
        origin: String = #fileID, line: Int = #line
    ) {
        if let describable = error as? DescribableError {
            title = describable.errorDescription ?? fallback
            message = describable.failureReason ?? describable.recoverySuggestion ?? ""
            isRetryable = describable.isRetryable
        } else if let localized = error as? LocalizedError {
            title = localized.errorDescription ?? fallback
            message = localized.failureReason ?? localized.recoverySuggestion ?? ""
            isRetryable = true
        } else {
            title = fallback
            message = "Something unexpected went wrong. Try again."
            isRetryable = true
            AppLog.shared.log(
                "unpresentable error reached a screen at \(origin):\(line) - \(error)",
                level: .error, category: "failure")
        }
    }
}

protocol DescribableError: LocalizedError {
    var isRetryable: Bool { get }
}

extension DescribableError {
    var isRetryable: Bool { true }
}
