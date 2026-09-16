//
//  Router.swift
//  aletheia
//
//  Created by Angelo Carasig on 15/8/2026.
//

import Observation
import SwiftUI

enum AppTab: Hashable {
    case home, library, search, sources, activity
}

@Observable
final class Router {
    var tab: AppTab = .home

    static let fallback = Router()
}

extension EnvironmentValues {
    @Entry var router = Router.fallback
}
