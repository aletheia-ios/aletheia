//
//  Theme.swift
//  aletheia
//
//  Created by Angelo Carasig on 4/8/2026.
//

import SwiftUI

struct Theme {
    static let `default` = Theme()
}

extension Animation {
    static let settle: Animation = .smooth(duration: 0.35)
}

extension AnyTransition {
    static func replace(reduceMotion: Bool) -> AnyTransition {
        reduceMotion ? .opacity : AnyTransition(.blurReplace)
    }
}

extension EnvironmentValues {
    @Entry var theme = Theme.default
}
