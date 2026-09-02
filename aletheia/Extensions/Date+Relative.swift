//
//  Date+Relative.swift
//  aletheia
//
//  Created by Angelo Carasig on 2/9/2026.
//

import Foundation

extension Date {
    func relative(
        _ style: Date.RelativeFormatStyle = .init(presentation: .numeric)
    ) -> String? {
        guard self > Constants.Cadence.epoch else { return nil }
        return formatted(style)
    }
}
