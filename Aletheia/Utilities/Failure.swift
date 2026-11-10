//
//  Failure.swift
//  Aletheia
//
//  Created by Angelo Carasig on 8/8/2026.
//

import Foundation

struct Failure: Equatable, Sendable {
    let title: String
    let message: String
    let isRetryable: Bool
    var isOffline = false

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
        if (error as? TrackerError) == .cancelled { return true }
        if (error as? CaptureFailure) == .cancelled { return true }
        return (error as? URLError)?.code == .cancelled
    }

    init(_ error: Error, fallback: String = "Something Went Wrong") {
        if let describable = error as? DescribableError {
            title = describable.errorDescription ?? fallback
            message = describable.failureReason ?? describable.recoverySuggestion ?? ""
            isRetryable = describable.isRetryable
            if case .offline? = error as? NetworkError { isOffline = true }
        } else if let localized = error as? LocalizedError {
            title = localized.errorDescription ?? fallback
            message = localized.failureReason ?? localized.recoverySuggestion ?? ""
            isRetryable = true
        } else {
            title = fallback
            message = "Something unexpected went wrong. Try again."
            isRetryable = true
        }
    }
}

protocol DescribableError: LocalizedError {
    var isRetryable: Bool { get }
}

extension DescribableError {
    var isRetryable: Bool { true }
}
