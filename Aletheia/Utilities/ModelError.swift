//
//  ModelError.swift
//  Aletheia
//
//  Created by Angelo Carasig on 6/10/2026.
//

import Foundation

enum ModelError: DescribableError {
    case unavailable
    case unsupportedContract(found: String?)
    case sideFile(name: String, reason: String)
    case malformed(String)
    case notEnoughSpace(needed: Int64, free: Int64)
    case download(file: String, done: Int64, total: Int64, underlying: any Error)
    case compile(any Error)
    case load(any Error)

    var errorDescription: String? {
        switch self {
        case .unavailable: "Model Not Downloaded"
        case .unsupportedContract: "Update Needed"
        case .sideFile, .malformed: "Couldn't Read the Model"
        case .notEnoughSpace: "Not Enough Space"
        case .download(_, _, _, let underlying):
            (underlying as? LocalizedError)?.errorDescription ?? "Couldn't Download the Model"
        case .compile, .load: "Couldn't Prepare the Model"
        }
    }

    var failureReason: String? {
        switch self {
        case .unavailable:
            "Download it in Settings."
        case .unsupportedContract:
            "Update \(Constants.App.name) to use this model."
        case .sideFile, .malformed, .compile, .load:
            "The model's files appear to be incomplete. Remove it and download it again."
        case .notEnoughSpace(let needed, _):
            "This model needs \(needed.formatted(.byteCount(style: .file))) free. Clear some space and try again."
        case .download(_, _, _, let underlying):
            (underlying as? LocalizedError)?.failureReason ?? "Check your connection and try again."
        }
    }

    var isRetryable: Bool {
        switch self {
        case .notEnoughSpace: true
        case .download(_, _, _, let underlying):
            (underlying as? DescribableError)?.isRetryable ?? true
        default: false
        }
    }
}
