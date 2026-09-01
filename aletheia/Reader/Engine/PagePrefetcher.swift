//
//  PagePrefetcher.swift
//  aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import Kingfisher
import UIKit

@MainActor
final class PagePrefetcher {
    private var prefetcher: ImagePrefetcher?
    private var warmed: [URL] = []

    private var count: Int
    private var width: CGFloat
    private var scale: CGFloat

    init(count: Int, width: CGFloat, scale: CGFloat) {
        self.count = max(0, count)
        self.width = width
        self.scale = scale
    }

    func configure(count: Int, width: CGFloat, scale: CGFloat) {
        let count = max(0, count)
        guard count != self.count || width != self.width || scale != self.scale else { return }

        self.count = count
        self.width = width
        self.scale = scale
        stop()
    }

    func update(visible: Range<Int>, in pages: [ReaderPage]) {
        guard count > 0, !pages.isEmpty else { return }

        let lower = max(0, visible.lowerBound - count)
        let upper = min(pages.count, visible.upperBound + count)
        guard lower < upper else { return }

        let band = pages[lower..<upper]
        let urls = band.map(\.url)
        guard urls != warmed else { return }

        warmed = urls
        prefetcher?.stop()

        let resources = Dictionary(grouping: band, by: \.headers)
        let sources = resources.map { headers, pages in
            (headers: headers, urls: pages.map(\.url))
        }

        guard let first = sources.first else { return }

        let prefetcher = ImagePrefetcher(
            urls: sources.count == 1 ? first.urls : urls,
            options: ReaderImage.options(headers: first.headers, width: width, scale: scale)
        )
        prefetcher.start()
        self.prefetcher = prefetcher
    }

    func stop() {
        prefetcher?.stop()
        prefetcher = nil
        warmed = []
    }
}
