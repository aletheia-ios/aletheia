//
//  PositionKeeper.swift
//  Aletheia
//
//  Created by Angelo Carasig on 1/12/2026.
//

import UIKit

@MainActor
final class PositionKeeper {
    struct Measure {
        let content: ReaderContent
        let frame: PageGeometry.Frame
    }

    private struct Hold {
        let item: ReaderItem
        let fraction: CGFloat
        let position: CGFloat
        var displaced = false
    }

    var geometry = PageGeometry()
    var collectionView: UICollectionView!
    var measuring: (() -> Measure)!
    var settled: (() -> Void)?

    private var mutations = 0
    private var held: Hold?
    private var pendingOffsetAdjustment: CGFloat = 0
    private var pendingInvalidation = false

    var isMutating: Bool { mutations > 0 }

    func begin() {
        mutations += 1
        guard mutations == 1 else { return }

        flush()

        let measure = measuring()
        let offset = measure.frame.mode.axis(of: collectionView.contentOffset)
        held = anchor(at: offset, in: measure).map {
            Hold(
                item: measure.content.flat[$0.index],
                fraction: $0.fraction,
                position: position(of: $0, in: measure)
            )
        }
    }

    func end() {
        guard mutations == 1 else {
            mutations = max(0, mutations - 1)
            return
        }
        settle()
        mutations = 0
        settled?()
    }

    func seek(to item: ReaderItem) {
        guard mutations > 0 else { return }
        held = Hold(item: item, fraction: 0, position: 0, displaced: true)
    }

    func release() {
        held = nil
    }

    func reanchor(to item: ReaderItem?) {
        if let item {
            seek(to: item)
        } else if mutations > 0 {
            held = nil
        }
    }

    func checkDisplaced() {
        guard var hold = held else { return }

        let measure = measuring()
        let mode = measure.frame.mode
        let viewport = mode.axis(of: collectionView.bounds.size)
        let offset = mode.axis(of: collectionView.contentOffset)
        guard offset > max(0, total(in: measure) - viewport) + 1 else { return }

        hold.displaced = true
        held = hold
    }

    func record(_ size: CGSize, for page: ReaderPage) {
        guard size.width > 0, size.height > 0 else { return }
        guard geometry.size(of: page) != size else { return }

        let measure = measuring()
        guard measure.content.contains(page.chapter) else { return }

        guard mutations == 0 else {
            geometry.record(size, for: page)
            pendingInvalidation = true
            return
        }

        guard measure.frame.mode.isContinuous else {
            geometry.record(size, for: page)
            return
        }

        let target = collectionView.contentOffset.y + pendingOffsetAdjustment
        let kept = anchor(at: target, in: measure)

        geometry.record(size, for: page)

        if let kept {
            pendingOffsetAdjustment += position(of: kept, in: measure) - target
        }

        scheduleInvalidation()
    }

    func flushForLayout() {
        flush()
        pendingOffsetAdjustment = 0
    }

    // MARK: Private

    private func anchor(at offset: CGFloat, in measure: Measure) -> PageGeometry.Anchor? {
        geometry.anchor(at: offset, in: measure.content.flat, frame: measure.frame)
    }

    private func position(of anchor: PageGeometry.Anchor, in measure: Measure) -> CGFloat {
        geometry.position(of: anchor, in: measure.content.flat, frame: measure.frame)
    }

    private func total(in measure: Measure) -> CGFloat {
        geometry.total(of: measure.content.flat, in: measure.frame)
    }

    private func scheduleInvalidation() {
        guard !pendingInvalidation else { return }
        pendingInvalidation = true

        Task { @MainActor [weak self] in
            guard let self, self.mutations == 0 else { return }
            self.flush()
        }
    }

    private func flush() {
        guard pendingInvalidation else { return }
        pendingInvalidation = false

        let adjustment = pendingOffsetAdjustment
        pendingOffsetAdjustment = 0

        invalidate(by: CGPoint(x: 0, y: adjustment))
    }

    private func invalidate(by adjustment: CGPoint) {
        let context = FullInvalidationContext()
        context.contentOffsetAdjustment = adjustment
        collectionView.collectionViewLayout.invalidateLayout(with: context)
        collectionView.layoutIfNeeded()
    }

    private func settle() {
        let hold = held
        held = nil

        let mode = measuring().frame.mode
        let axis = { mode.axis(of: self.collectionView.contentOffset) }
        let viewport = mode.axis(of: collectionView.bounds.size)

        repeat {
            collectionView.layoutIfNeeded()

            let measure = measuring()

            var target: CGFloat?
            if let hold, let index = measure.content.position(of: hold.item) {
                let anchor = PageGeometry.Anchor(index: index, fraction: hold.fraction)
                let walked = position(of: anchor, in: measure)
                let restored = min(max(0, walked), max(0, total(in: measure) - viewport))

                let needed = hold.displaced || abs(walked - hold.position) > 1
                if needed, abs(restored - axis()) > 1 { target = restored }
            }

            guard target != nil || pendingInvalidation else { return }
            pendingInvalidation = false

            let offset = axis()
            invalidate(by: mode.point(along: target.map { $0 - offset } ?? 0))

            if let target, abs(axis() - target) > 1 {
                var point = collectionView.contentOffset
                if mode.isVertical { point.y = target } else { point.x = target }
                setOffsetWithoutAnimation(point)
            }
        } while pendingInvalidation
    }

    private func setOffsetWithoutAnimation(_ offset: CGPoint) {
        UIView.performWithoutAnimation {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            collectionView.setContentOffset(offset, animated: false)
            CATransaction.commit()
        }
    }
}

private final class FullInvalidationContext: UICollectionViewLayoutInvalidationContext {
    override var invalidateEverything: Bool { true }
}
