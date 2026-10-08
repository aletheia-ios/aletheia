//
//  KeychainError.swift
//  aletheia
//
//  Created by Angelo Carasig on 5/8/2026.
//

import Foundation

enum KeychainError: DescribableError {
    case unexpectedStatus(OSStatus)
    case encodingFailed(Error)
    case decodingFailed(Error)

    var errorDescription: String? {
        switch self {
        case .unexpectedStatus:
            return "Couldn't Access the Keychain"
        case .encodingFailed:
            return "Couldn't Save to the Keychain"
        case .decodingFailed:
            return "Couldn't Read from the Keychain"
        }
    }

    var failureReason: String? {
        guard case .unexpectedStatus(let status) = self else { return nil }
        return "iOS returned status \(status)."
    }
}
