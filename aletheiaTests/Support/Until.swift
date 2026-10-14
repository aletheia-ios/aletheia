//
//  Until.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 15/10/2026.
//

import Observation

@MainActor
func until(_ condition: @escaping @MainActor @Sendable () -> Bool) async {
    for await held in Observations(condition) where held { return }
}
