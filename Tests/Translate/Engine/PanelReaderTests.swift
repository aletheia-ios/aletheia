//
//  PanelReaderTests.swift
//  Tests
//
//  Created by Angelo Carasig on 15/11/2026.
//

import Testing
import UIKit

@testable import Aletheia

@MainActor
@Suite("PanelReader", .timeLimit(.minutes(1)))
struct PanelReaderTests {

    private static let lasso: [[CGPoint]] = [
        [
            CGPoint(x: 0.02, y: 0.02), CGPoint(x: 0.98, y: 0.02), CGPoint(x: 0.98, y: 0.98),
            CGPoint(x: 0.02, y: 0.98),
        ]
    ]

    private static func panel(_ text: String) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let size = CGSize(width: 600, height: 200)

        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            text.draw(
                at: CGPoint(x: 30, y: 50),
                withAttributes: [
                    .font: UIFont.boldSystemFont(ofSize: 90), .foregroundColor: UIColor.black,
                ])
        }
    }

    @Test
    func readsText() async throws {
        let lines = try await PanelReader.read(
            Self.panel("HELLO"), strokes: Self.lasso, brush: 0.01,
            expecting: Locale.Language(identifier: "en"))

        #expect(lines.joined(separator: " ").uppercased().contains("HELLO"))
    }

    @Test
    func outsidePanel() async {
        await #expect(throws: TranslationError.outsidePanel) {
            try await PanelReader.read(
                Self.panel("HELLO"), strokes: [[CGPoint(x: 5, y: 5), CGPoint(x: 6, y: 6)]],
                brush: 0.001,
                expecting: nil)
        }
    }
}
