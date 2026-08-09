//
//  Date+DayKey.swift
//  aletheia
//
//  Created by Angelo Carasig on 9/8/2026.
//

import Foundation

extension Date {
    var localDayKey: Int {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: self)
        return (parts.year ?? 0) * 10_000 + (parts.month ?? 0) * 100 + (parts.day ?? 0)
    }
}
