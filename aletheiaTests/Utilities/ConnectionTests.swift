//
//  ConnectionTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 3/10/2026.
//

import Foundation
import Testing
@testable import aletheia

@Suite("Connection")
struct ConnectionTests {

    @Test(arguments: ["utun3", "ipsec0", "ppp0", "tun0", "tap0"])
    func tunnel(name: String) {
        let isTunnel = Connection.isTunnel(name: name)

        #expect(isTunnel)
    }

    @Test(arguments: ["en0", "pdp_ip0", "lo0", "awdl0", "bridge100"])
    func ordinary(name: String) {
        let isTunnel = Connection.isTunnel(name: name)

        #expect(!isTunnel)
    }
}
