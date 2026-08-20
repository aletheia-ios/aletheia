//
//  MappedArray.swift
//  aletheia
//
//  Created by Angelo Carasig on 14/8/2026.
//

import Foundation

struct MappedArray<Element>: Sendable {
    private let data: Data
    private let offset: Int
    let count: Int

    init(data: Data, offset: Int, count: Int) {
        self.data = data
        self.offset = offset
        self.count = count
    }

    func withUnsafeBufferPointer<R>(_ body: (UnsafeBufferPointer<Element>) throws -> R) rethrows
        -> R
    {
        try data.withUnsafeBytes { raw in
            let base = raw.baseAddress!.advanced(by: offset)
            return try body(
                UnsafeBufferPointer(
                    start: base.assumingMemoryBound(to: Element.self),
                    count: count))
        }
    }

    subscript(index: Int) -> Element {
        withUnsafeBufferPointer { $0[index] }
    }
}
