//
//  PagePrefetcher.swift
//  Aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import Kingfisher
import UIKit

@MainActor
final class PagePrefetcher {
    private enum Limit {
        static let downloads = 5
    }

    private struct Key: Equatable {
        let url: URL
        let headers: [String: String]
    }

    private struct Group {
        let headers: [String: String]
        let local: Bool
        var urls: [URL]
    }

    private var active: ImagePrefetcher?
    private var queue: [Group] = []
    private var warmed: [Key] = []
    private var band: (range: Range<Int>, revision: Int)?
    private var generation = 0

    private var count: Int
    private var width: CGFloat
    private var scale: CGFloat
    private let downloader: ImageDownloader

    init(count: Int, width: CGFloat, scale: CGFloat, downloader: ImageDownloader = .default) {
        self.count = max(0, count)
        self.width = width
        self.scale = scale
        self.downloader = downloader
    }

    isolated deinit {
        active?.stop()
    }

    func configure(count: Int, width: CGFloat, scale: CGFloat) {
        let count = max(0, count)
        guard count != self.count || width != self.width || scale != self.scale else { return }

        self.count = count
        self.width = width
        self.scale = scale
        stop()
    }

    func update(visible: Range<Int>, in pages: [ReaderPage], revision: Int) {
        guard count > 0, !pages.isEmpty else { return }

        let lower = max(0, visible.lowerBound - count)
        let upper = min(pages.count, visible.upperBound + count)
        guard lower < upper else { return }

        if let band, band.range == lower..<upper, band.revision == revision { return }
        band = (lower..<upper, revision)

        let ordered = (lower..<upper).sorted { a, b in
            let da = Self.distance(of: a, from: visible)
            let db = Self.distance(of: b, from: visible)
            return da == db ? a > b : da < db
        }
        let keys = ordered.map { Key(url: pages[$0].url, headers: pages[$0].headers) }
        guard keys != warmed else { return }

        cancel()
        warmed = keys

        var groups: [Group] = []
        for key in keys {
            if let slot = groups.firstIndex(where: {
                $0.headers == key.headers && $0.local == key.url.isFileURL
            }) {
                groups[slot].urls.append(key.url)
            } else {
                groups.append(
                    Group(headers: key.headers, local: key.url.isFileURL, urls: [key.url]))
            }
        }
        queue = groups
        startNext()
    }

    func stop() {
        cancel()
        warmed = []
        band = nil
    }

    static func distance(of index: Int, from visible: Range<Int>) -> Int {
        if index < visible.lowerBound { return visible.lowerBound - index }
        if index >= visible.upperBound { return index - visible.upperBound + 1 }
        return 0
    }

    private func cancel() {
        generation += 1
        active?.stop()
        active = nil
        queue = []
    }

    private func startNext() {
        guard !queue.isEmpty else {
            active = nil
            return
        }

        let group = queue.removeFirst()
        let generation = generation
        let prefetcher = ImagePrefetcher(
            urls: group.urls,
            options: ReaderImage.options(
                headers: group.headers, width: width, scale: scale, local: group.local)
                + [.downloader(downloader)],
            completionHandler: { [weak self] _, _, _ in
                Task { @MainActor [weak self] in
                    guard let self, self.generation == generation else { return }
                    self.startNext()
                }
            }
        )
        prefetcher.maxConcurrentDownloads = Limit.downloads
        active = prefetcher
        prefetcher.start()
    }
}
