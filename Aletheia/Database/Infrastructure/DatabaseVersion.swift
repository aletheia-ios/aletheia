//
//  DatabaseVersion.swift
//  Aletheia
//
//  Created by Angelo Carasig on 4/8/2026.
//

import Foundation

struct DatabaseVersion: Comparable, Sendable {
    let major: Int
    let minor: Int
    let patch: Int

    var description: String {
        "v\(major).\(minor).\(patch)"
    }

    var number: String {
        "\(major).\(minor).\(patch)"
    }

    init(_ major: Int, _ minor: Int = 0, _ patch: Int = 0) {
        self.major = major
        self.minor = minor
        self.patch = patch
    }

    static func < (lhs: DatabaseVersion, rhs: DatabaseVersion) -> Bool {
        if lhs.major != rhs.major { return lhs.major < rhs.major }
        if lhs.minor != rhs.minor { return lhs.minor < rhs.minor }
        return lhs.patch < rhs.patch
    }

    func createMigrationName(description: String) -> String {
        "\(self.description) \(description)".replacingOccurrences(of: " ", with: "_")
    }

    init?(migration name: String) {
        let head = name.split(separator: "_", maxSplits: 1).first ?? ""
        let parts = head.dropFirst().split(separator: ".").compactMap { Int($0) }
        guard head.hasPrefix("v"), parts.count == 3 else { return nil }
        self.init(parts[0], parts[1], parts[2])
    }

    init?(marketing string: String) {
        let parts = string.split(separator: ".").compactMap { Int($0) }
        guard (2...3).contains(parts.count) else { return nil }
        self.init(parts[0], parts[1], parts.count == 3 ? parts[2] : 0)
    }
}
