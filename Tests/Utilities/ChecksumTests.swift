//
//  ChecksumTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Testing

@testable import Aletheia

@Suite("Checksum")
struct ChecksumTests {

    @Test
    func vectors() {
        #expect(
            Checksum.hex("") == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
        #expect(
            Checksum.hex("abc")
                == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    }

    @Test
    func distinct() {
        let a = Checksum.hex("origin/1")
        let b = Checksum.hex("origin/2")

        #expect(a.count == 64)
        #expect(b.count == 64)
        #expect(a != b)
    }
}
