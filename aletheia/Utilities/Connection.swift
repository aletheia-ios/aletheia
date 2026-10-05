//
//  Connection.swift
//  aletheia
//
//  Created by Angelo Carasig on 3/10/2026.
//

import Foundation
import Network
import Observation

@MainActor
@Observable
final class Connection {
    private(set) var usesVPN = false
    private(set) var usesCellular = false

    @ObservationIgnored private let monitor = NWPathMonitor()

    private nonisolated static let tunnelPrefixes = ["utun", "ipsec", "ppp", "tun", "tap"]

    nonisolated init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let vpn = path.availableInterfaces.contains {
                $0.type == .other && Connection.isTunnel(name: $0.name)
            }
            let cellular = path.usesInterfaceType(.cellular)
            Task { @MainActor [weak self] in
                self?.usesVPN = vpn
                self?.usesCellular = cellular
            }
        }
        monitor.start(queue: DispatchQueue(label: "moe.aletheia.connection"))
    }

    nonisolated static func isTunnel(name: String) -> Bool {
        tunnelPrefixes.contains { name.hasPrefix($0) }
    }
}
