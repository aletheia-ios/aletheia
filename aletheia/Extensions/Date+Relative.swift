//
//  Date+Relative.swift
//  aletheia
//
//  Created by Angelo Carasig on 2/9/2026.
//

import Foundation

extension Date {
    var known: Date? {
        self > Constants.Cadence.epoch ? self : nil
    }

    func relative(
        _ style: Date.RelativeFormatStyle = .init(presentation: .numeric)
    ) -> String? {
        known?.formatted(style)
    }
}
