//
//  ContractVersion.swift
//  aletheia
//
//  Created by Angelo Carasig on 5/9/2026.
//

import Foundation

struct ContractVersion: Codable, Sendable, Hashable, Comparable, CustomStringConvertible {
    let major: Int
    let minor: Int

    var description: String { "\(major).\(minor)" }

    static func < (lhs: ContractVersion, rhs: ContractVersion) -> Bool {
        (lhs.major, lhs.minor) < (rhs.major, rhs.minor)
    }

    init(major: Int, minor: Int) {
        self.major = major
        self.minor = minor
    }

    init(from decoder: any Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        let parts = raw.split(separator: ".")
        guard parts.count == 2, let major = Int(parts[0]), let minor = Int(parts[1]) else {
            throw DecodingError.dataCorrupted(
                .init(
                    codingPath: decoder.codingPath,
                    debugDescription: "expected major.minor, got \(raw)"))
        }
        self.major = major
        self.minor = minor
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(description)
    }
}

enum SourceContract {
    static let supported: ClosedRange<Int> = 1...1

    static func speaks(_ version: ContractVersion) -> Bool {
        supported.contains(version.major)
    }
}
