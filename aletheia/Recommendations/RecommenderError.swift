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

    var errorDescription: String? {
        switch self {
        case .unavailable: "Recommendations Unavailable"
        case .unsupportedContract: "Recommendations Need an Update"
        case .sideFile, .malformed: "Couldn't Read the Recommendation Model"
        }
    }

    var failureReason: String? {
        switch self {
        case .unavailable:
            "Download a recommendation model in Settings."
        case .unsupportedContract:
            "This model was built for a different version of \(Constants.App.name)."
        case .sideFile, .malformed:
            "The model's files appear to be incomplete. Remove it and download it again."
        }
    }

    var isRetryable: Bool { false }

    var detail: String {
        switch self {
        case .unavailable: "no model selected"
        case .unsupportedContract(let found): "contract \(found ?? "missing")"
        case .sideFile(let name, let reason): "\(name): \(reason)"
        case .malformed(let reason): reason
        }
    }
}
