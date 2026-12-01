//
//  ChapterProximity.swift
//  Aletheia
//
//  Created by Angelo Carasig on 1/12/2026.
//

import CoreGraphics

struct ChapterProximity {
    private var requestedNext = false
    private var requestedPrevious = false

    mutating func reset() {
        requestedNext = false
        requestedPrevious = false
    }

    mutating func check(
        offset: CGFloat,
        extent: CGFloat,
        content: CGFloat,
        threshold: CGFloat
    ) -> [ReaderController.Position] {
        var needed: [ReaderController.Position] = []

        let fromStart = offset
        let fromEnd = content - (offset + extent)

        if fromEnd < threshold {
            if !requestedNext {
                requestedNext = true
                needed.append(.end)
            }
        } else {
            requestedNext = false
        }

        if fromStart < threshold {
            if !requestedPrevious {
                requestedPrevious = true
                needed.append(.start)
            }
        } else {
            requestedPrevious = false
        }

        return needed
    }
}
