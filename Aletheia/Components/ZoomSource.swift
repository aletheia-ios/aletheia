//
//  ZoomSource.swift
//  Aletheia
//
//  Created by Angelo Carasig on 8/9/2026.
//

import SwiftUI

struct ZoomSource: Equatable {
    let id: String
    let namespace: Namespace.ID
}

extension View {
    @ViewBuilder
    func zoomSource(_ source: ZoomSource?) -> some View {
        if let source {
            matchedTransitionSource(id: source.id, in: source.namespace)
        } else {
            self
        }
    }
}
