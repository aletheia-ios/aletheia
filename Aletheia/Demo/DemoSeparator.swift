//
//  DemoSeparator.swift
//  Aletheia
//
//  Created by Angelo Carasig on 8/11/2026.
//

#if DEBUG
    import Foundation

    enum DemoSeparator {
        static func staged(_ model: ReaderSeparatorModel) -> ReaderSeparatorModel {
            var model = model

            if DemoMode.holds("separator-start") {
                model.terminal = nil
                model.continuity = nil
                model.gap = nil
                model.event = nil
                model.trackers = []
                model.destination = .startOfSeries
            }

            if DemoMode.holds("separator-caught-up") {
                model.destination = .caughtUp
                model.completable = true
            }

            if DemoMode.holds("separator-gap") {
                model.gap = .init(from: 12, to: 14, count: 2, sources: ["MangaDex", "MangaKatana"])
            }

            if DemoMode.holds("separator-trackers") {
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
#endif
