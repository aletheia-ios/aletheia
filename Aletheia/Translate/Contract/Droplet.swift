//
//  Droplet.swift
//  Aletheia
//
//  Created by Angelo Carasig on 31/8/2026.
//

import NaturalLanguage
import SwiftUI

struct Droplet: Identifiable, Equatable {
    let id = UUID()
    let strokes: [[CGPoint]]
    let brush: CGFloat
    let origin: Origin
    var phase: Phase = .reading
    var translates = true
    var lines: [String] = [] {
        didSet { text = Self.joined(lines) }
    }

    private(set) var text: String?

    private static func joined(_ lines: [String]) -> String? {
        guard !lines.isEmpty else { return nil }
        let joined = lines.joined(separator: " ")
        switch NLLanguageRecognizer.dominantLanguage(for: joined) {
        case .japanese, .simplifiedChinese, .traditionalChinese: return lines.joined()
        default: return joined
        }
    }

    enum Origin {
        case drawn
        case found
    }

    enum Phase: Equatable {
        case reading
        case read
        case translating(String)
        case done(String)
        case blank
        case unavailable(String?)
        case failed(TranslationError)

        var name: String {
            switch self {
            case .reading: "reading"
            case .read: "read"
            case .translating: "translating"
            case .done: "done"
            case .blank: "blank"
            case .unavailable: "unavailable"
            case .failed(let error): "failed(\(error))"
            }
        }
    }

    func overlaps(_ stroke: [CGPoint], within reach: CGFloat, in size: CGSize) -> Bool {
        let near = strokes.contains {
            StrokeGeometry.distance(from: $0, to: stroke, in: size) <= reach
        }

        guard !near else { return true }

        let region = DropletShape(strokes: strokes, brush: brush)
            .path(in: CGRect(origin: .zero, size: size))

        return stroke.contains {
            region.contains(CGPoint(x: $0.x * size.width, y: $0.y * size.height))
        }
    }
}
