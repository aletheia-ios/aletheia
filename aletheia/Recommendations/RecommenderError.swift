//
//  RecommenderError.swift
//  aletheia
//
//  Created by Angelo Carasig on 6/10/2026.
//

import Foundation

enum RecommenderError: DescribableError {
    case unavailable
    case unsupportedContract(found: String?)
    case sideFile(name: String, reason: String)
    case malformed(String)
    case notEnoughSpace(needed: Int64)

    var errorDescription: String? {
        switch self {
        case .unavailable: "Recommendations Unavailable"
        case .unsupportedContract: "Recommendations Need an Update"
        case .sideFile, .malformed: "Couldn't Read the Recommendation Model"
        case .notEnoughSpace: "Not Enough Space"
        }
    }

    var failureReason: String? {
        switch self {
        case .unavailable:
            "Download a recommendation model in Settings."
        case .unsupportedContract:
            "Update \(Constants.App.name) to use this model."
        case .sideFile, .malformed:
            "The model's files appear to be incomplete. Remove it and download it again."
        case .notEnoughSpace(let needed):
            "This model needs \(needed.formatted(.byteCount(style: .file))) free. Clear some space and try again."
        }
    }

    var isRetryable: Bool {
        if case .notEnoughSpace = self { return true }
        return false
    }

    var detail: String {
        switch self {
        case .unavailable: "no model selected"
        case .unsupportedContract(let found): "contract \(found ?? "missing")"
        case .sideFile(let name, let reason): "\(name): \(reason)"
        case .malformed(let reason): reason
        case .notEnoughSpace(let needed): "needs \(needed) bytes free"
        }
    }
}
