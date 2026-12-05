//
//  ReaderSeparatorViewTests.swift
//  Tests
//
//  Created by Angelo Carasig on 2/12/2026.
//

import SwiftUI
import Testing
import UIKit

@testable import Aletheia

@Suite("ReaderSeparatorView")
@MainActor
struct ReaderSeparatorViewTests {

    enum Case: CaseIterable, CustomTestStringConvertible {
        case upNext
        case upNextContinuity
        case loading
        case failed
        case caughtUp
        case startOfSeries
        case gap
        case oneTracker
        case threeTrackers

        var testDescription: String { String(describing: self) }

        var model: ReaderSeparatorModel {
            let terminal = ReaderSeparatorModel.Terminal(number: 12, title: "The Return")
            var model = ReaderSeparatorModel(
                boundary: .after(1),
                direction: .forward,
                terminal: terminal,
                destination: .chapter(number: 13, title: "The Road")
            )

            switch self {
            case .upNext:
                break
            case .upNextContinuity:
                model.continuity = .init(
                    source: "MangaDex", scanlator: "Team A", language: "English"
                )
            case .loading:
                model.destination = .loading(number: 13)
            case .failed:
                model.destination = .failed(.fetchFailed(13, reason: "Timed out"))
            case .caughtUp:
                model.destination = .caughtUp
                model.completable = true
            case .startOfSeries:
                model = ReaderSeparatorModel(
                    boundary: .start,
                    direction: .forward,
                    terminal: nil,
                    destination: .startOfSeries
                )
            case .gap:
                model.gap = .init(from: 12, to: 14, count: 2, sources: ["MangaDex", "MangaKatana"])
            case .oneTracker:
                model.crossed = true
                model.event = .recorded
                model.trackers = [
                    .init(id: "anilist", name: "AniList", state: .tracked)
                ]
            case .threeTrackers:
                model.crossed = true
                model.event = .recorded
                model.trackers = [
                    .init(id: "anilist", name: "AniList", state: .tracked),
                    .init(id: "myanimelist", name: "MyAnimeList", state: .errored("Offline")),
                    .init(id: "kitsu", name: "Kitsu", state: .queued),
                ]
            }

            return model
        }
    }

    @Test(arguments: Case.allCases, [DynamicTypeSize.large, .accessibility5])
    func measuredHeightMatchesModel(model: Case, size: DynamicTypeSize) {
        let view = ReaderSeparatorView(model: model.model, onRetry: {})
            .environment(\.dynamicTypeSize, size)
        let controller = UIHostingController(rootView: view)
        let measured = controller.sizeThatFits(
            in: CGSize(width: 390, height: CGFloat.infinity)
        ).height
        let expected = model.model.height(for: UIContentSizeCategory(size))

        #expect(
            abs(measured - expected) <= 0.5,
            "\(model) at \(size): measured \(measured), model \(expected)"
        )
    }
}
