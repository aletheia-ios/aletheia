//
//  PanelReader.swift
//  Aletheia
//
//  Created by Angelo Carasig on 31/8/2026.
//

import SwiftUI
import UIKit
import Vision

enum PanelReader {
    private static func request() -> RecognizeTextRequest {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate

        if let language = TranslationConfiguration.expected {
            request.recognitionLanguages = [language]
        } else {
            request.automaticallyDetectsLanguage = true
        }

        return request
    }

    @concurrent
    static func read(
        _ panel: UIImage,
        strokes: [[CGPoint]],
        brush: CGFloat,
        expecting language: Locale.Language?
    ) async throws -> [String] {
        let crop = try crop(panel, strokes: strokes, brush: brush)

        guard let image = crop.cgImage else { throw TranslationError.notDrawable }

        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate

        if let language {
            request.recognitionLanguages = [language]
        } else {
            request.automaticallyDetectsLanguage = true
        }

        let observations = try await request.perform(on: image)

        return
            observations
            .compactMap {
                $0.topCandidates(1).first?.string.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            .filter { !$0.isEmpty }
    }

    private static func crop(
        _ panel: UIImage,
        strokes: [[CGPoint]],
        brush: CGFloat
    ) throws -> UIImage {
        let bounds = CGRect(origin: .zero, size: panel.size)
        let shape = DropletShape(strokes: strokes, brush: brush).path(in: bounds)
        let region = shape.boundingRect.intersection(bounds)

        guard !region.isEmpty, region.width >= 1, region.height >= 1 else {
            throw TranslationError.outsidePanel
        }

        let format = UIGraphicsImageRendererFormat()
        format.scale = panel.scale
        format.opaque = true

        return UIGraphicsImageRenderer(size: region.size, format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: region.size))

            context.cgContext.translateBy(x: -region.minX, y: -region.minY)
            context.cgContext.addPath(shape.cgPath)
            context.cgContext.clip()

            panel.draw(in: bounds)
        }
    }
}
