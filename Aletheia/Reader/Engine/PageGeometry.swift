//
//  PageGeometry.swift
//  Aletheia
//
//  Created by Angelo Carasig on 1/12/2026.
//

import UIKit

struct PageGeometry {
    struct Frame {
        let mode: Orientation
        let width: CGFloat
        let viewport: CGSize
    }

    struct Anchor: Equatable {
        let index: Int
        let fraction: CGFloat
    }

    private var sizes: [ReaderPage: CGSize] = [:]
    private var ratios: [ReaderChapter.ID: CGFloat] = [:]
    private var samples: [ReaderChapter.ID: [CGFloat]] = [:]
    private var separatorExtents: [ReaderBoundary: CGFloat] = [:]

    func size(of page: ReaderPage) -> CGSize? {
        sizes[page]
    }

    mutating func record(_ size: CGSize, for page: ReaderPage) {
        sizes[page] = size
        learn(ratio: size.height / size.width, for: page.chapter)
    }

    mutating func record(sizesOf pages: [ReaderPage]) {
        for page in pages {
            guard let size = page.size, size.width > 0, size.height > 0 else { continue }
            record(size, for: page)
        }
    }

    mutating func forget(_ pages: [ReaderPage]) {
        for page in pages {
            sizes[page] = nil
        }
    }

    mutating func reset() {
        sizes.removeAll()
        ratios.removeAll()
        samples.removeAll()
        separatorExtents.removeAll()
    }

    mutating func refreshSeparatorExtents(
        in flat: [ReaderItem],
        height: (ReaderBoundary) -> CGFloat?
    ) {
        var extents: [ReaderBoundary: CGFloat] = [:]
        for item in flat {
            guard case .separator(let boundary) = item else { continue }
            extents[boundary] = height(boundary) ?? ReaderSeparatorModel.Metrics.destination
        }
        separatorExtents = extents
    }

    func extent(of item: ReaderItem, in frame: Frame) -> CGFloat {
        guard frame.mode.isContinuous else {
            return frame.mode.axis(of: frame.viewport)
        }

        switch item {
        case .page(let page):
            return height(for: page, width: frame.width, mode: frame.mode)
        case .separator(let boundary):
            return separatorExtents[boundary] ?? ReaderSeparatorModel.Metrics.destination
        }
    }

    func total(of flat: [ReaderItem], in frame: Frame) -> CGFloat {
        flat.reduce(CGFloat.zero) { $0 + extent(of: $1, in: frame) }
    }

    func anchor(at offset: CGFloat, in flat: [ReaderItem], frame: Frame) -> Anchor? {
        guard !flat.isEmpty else { return nil }

        var top: CGFloat = 0
        for (index, item) in flat.enumerated() {
            let extent = extent(of: item, in: frame)
            if offset < top + extent || index == flat.count - 1 {
                let fraction = extent > 0 ? (offset - top) / extent : 0
                return Anchor(index: index, fraction: min(max(0, fraction), 1))
            }
            top += extent
        }
        return Anchor(index: flat.count - 1, fraction: 1)
    }

    func position(of anchor: Anchor, in flat: [ReaderItem], frame: Frame) -> CGFloat {
        guard anchor.index < flat.count else { return 0 }

        var top: CGFloat = 0
        for item in flat.prefix(anchor.index) {
            top += extent(of: item, in: frame)
        }
        return top + extent(of: flat[anchor.index], in: frame) * anchor.fraction
    }

    static func nudged(from scrollView: UIScrollView, forward: Bool) -> CGPoint? {
        let step = scrollView.bounds.height * Nudge.factor
        var offset = scrollView.contentOffset
        offset.y += forward ? step : -step
        offset.y = min(
            max(0, offset.y),
            max(0, scrollView.contentSize.height - scrollView.bounds.height)
        )
        guard abs(offset.y - scrollView.contentOffset.y) > 1 else { return nil }
        return offset
    }

    // MARK: Private

    private enum Nudge {
        static let factor: CGFloat = 0.9
    }

    private func height(for page: ReaderPage, width: CGFloat, mode: Orientation) -> CGFloat {
        if let size = sizes[page], size.width > 0 {
            return width * (size.height / size.width)
        }
        return width * (ratios[page.chapter] ?? mode.fallbackPageRatio)
    }

    private mutating func learn(ratio: CGFloat, for chapter: ReaderChapter.ID) {
        guard ratio.isFinite, ratio > 0 else { return }

        var seen = samples[chapter, default: []]
        guard seen.count < ReaderConfiguration.Defaults.ratioSampleCap else { return }
        seen.append(ratio)
        samples[chapter] = seen

        guard seen.count >= ReaderConfiguration.Defaults.ratioSampleMinimum else { return }
        let sorted = seen.sorted()
        ratios[chapter] = sorted[sorted.count / 2]
    }
}

extension Orientation {
    func axis(of point: CGPoint) -> CGFloat {
        isVertical ? point.y : point.x
    }

    func axis(of size: CGSize) -> CGFloat {
        isVertical ? size.height : size.width
    }

    func middle(of rect: CGRect) -> CGFloat {
        isVertical ? rect.midY : rect.midX
    }

    func point(along value: CGFloat) -> CGPoint {
        isVertical ? CGPoint(x: 0, y: value) : CGPoint(x: value, y: 0)
    }
}
