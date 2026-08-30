//
//  Router.swift
//  aletheia
//
//  Created by Angelo Carasig on 15/8/2026.
//

import Observation
import SwiftUI

@Observable
final class Router {
    var tab: AppTab = .home
}

extension EnvironmentValues {
    @Entry var router = Router()
}
