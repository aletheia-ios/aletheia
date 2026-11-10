//
//  StableHash.swift
//  Aletheia
//
//  Created by Angelo Carasig on 14/8/2026.
//

import Foundation

enum StableHash {
    private static let offset: UInt64 = 0xCBF2_9CE4_8422_2325
    private static let prime: UInt64 = 0x0000_0100_0000_01B3

    static func hash(_ value: String) -> UInt64 {
        var h = offset
        for byte in value.utf8 {
            h ^= UInt64(byte)
            h = h &* prime
        }
        return h
    }
}
