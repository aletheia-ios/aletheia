//
//  Keychain.swift
//  Aletheia
//
//  Created by Angelo Carasig on 5/8/2026.
//

enum Keychain {
    static let sources = KeychainStore(service: "moe.aletheia.sources")
    static let trackers = KeychainStore(service: "moe.aletheia.trackers")
    static let sourceSettings = KeychainStore(service: "moe.aletheia.sources.settings")
}
