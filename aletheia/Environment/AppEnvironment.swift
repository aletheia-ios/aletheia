//
//  AppEnvironment.swift
//  aletheia
//
//  Created by Angelo Carasig on 5/8/2026.
//

import SwiftUI

extension EnvironmentValues {
    @Entry var database: DatabaseClient = Compositor.current.database
    @Entry var compositor: Compositor = .current
}
