//
//  PackageError.swift
//  aletheia
//
//  Created by Angelo Carasig on 5/9/2026.
//

import Foundation

enum PackageError: DescribableError {
    case missingFile(String)
    case badManifest(String)
    case badSlug(String)
    case badHost(String)
    case unresolvedURL(field: String, value: String)
    case contractUnsupported(ContractVersion)
    case appTooOld(String)
    case tooLarge(Int)

    var errorDescription: String? {
        switch self {
        case .missingFile, .badManifest, .badSlug, .badHost, .unresolvedURL:
            "Source Package Is Damaged"
        case .contractUnsupported: "Source Needs Updating"
        case .appTooOld: "Aletheia Needs Updating"
        case .tooLarge: "Source Is Too Large"
        }
    }

    var failureReason: String? {
        switch self {
        case .missingFile, .badManifest, .badSlug, .badHost, .unresolvedURL:
            "It isn't put together the way Aletheia expects. Whoever publishes it will need to fix it."
        case .contractUnsupported(let version):
            "It was built for a newer version of Aletheia."
        case .appTooOld(let version):
            "This source needs Aletheia \(version) or later."
        case .tooLarge(let bytes):
            "It's \(bytes.formatted(.byteCount(style: .file))), which is larger than a source should be."
        }
    }
}
