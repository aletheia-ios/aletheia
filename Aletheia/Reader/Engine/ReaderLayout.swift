//
//  ReaderLayout.swift
//  Aletheia
//
//  Created by Angelo Carasig on 1/12/2026.
//

import UIKit

@MainActor
enum ReaderLayout {
    static func make(
        mode: Orientation,
        padding: CGFloat,
        items: @escaping (Int) -> [ReaderItem]?,
        extent: @escaping (ReaderItem, CGFloat) -> CGFloat
    ) -> UICollectionViewCompositionalLayout {
        let configuration = UICollectionViewCompositionalLayoutConfiguration()
        configuration.scrollDirection = mode.isVertical ? .vertical : .horizontal

        return UICollectionViewCompositionalLayout(
            sectionProvider: { index, environment in
                guard let sectionItems = items(index), !sectionItems.isEmpty else { return nil }

                if mode.isPaged {
                    return pagedSection()
                }

                return continuousSection(
                    items: sectionItems,
                    padding: padding,
                    environment: environment,
                    extent: extent
                )
            },
            configuration: configuration
        )
    }

    static func collectionView(
        frame: CGRect, layout: UICollectionViewLayout, mode: Orientation
    ) -> UICollectionView {
        let collectionView = UICollectionView(frame: frame, collectionViewLayout: layout)
        collectionView.backgroundColor = .clear
        collectionView.showsVerticalScrollIndicator = false
        collectionView.showsHorizontalScrollIndicator = false
        collectionView.contentInsetAdjustmentBehavior = .never
        collectionView.isPagingEnabled = mode.isPaged
        ReaderCells.register(in: collectionView)
        collectionView.semanticContentAttribute = semantics(for: mode)
        return collectionView
    }

    static func semantics(for mode: Orientation) -> UISemanticContentAttribute {
        mode.isRightToLeft ? .forceRightToLeft : .forceLeftToRight
    }

    static func centremostPath(in collectionView: UICollectionView, mode: Orientation) -> IndexPath?
    {
        let bounds = collectionView.bounds
        guard
            let candidates = collectionView.collectionViewLayout
                .layoutAttributesForElements(in: bounds)
        else { return nil }

        let centre = mode.middle(of: bounds)

        var best: (path: IndexPath, distance: CGFloat)?
        for attributes in candidates where attributes.representedElementCategory == .cell {
            let distance = abs(mode.middle(of: attributes.frame) - centre)
            if best == nil || distance < best!.distance {
                best = (attributes.indexPath, distance)
            }
        }

        return best?.path
    }

    private static func pagedSection() -> NSCollectionLayoutSection {
        let size = NSCollectionLayoutSize(
            widthDimension: .fractionalWidth(1),
            heightDimension: .fractionalHeight(1)
        )
        let item = NSCollectionLayoutItem(layoutSize: size)
        let group = NSCollectionLayoutGroup.horizontal(layoutSize: size, subitems: [item])
        return NSCollectionLayoutSection(group: group)
    }

    private static func continuousSection(
        items sectionItems: [ReaderItem],
        padding: CGFloat,
        environment: any NSCollectionLayoutEnvironment,
        extent: (ReaderItem, CGFloat) -> CGFloat
    ) -> NSCollectionLayoutSection {
        let containerWidth = environment.container.effectiveContentSize.width
        let width = max(1, containerWidth - padding * 2)
        let heights = sectionItems.map { extent($0, width) }
        let total = heights.reduce(0, +)

        let group = NSCollectionLayoutGroup.custom(
            layoutSize: NSCollectionLayoutSize(
                widthDimension: .fractionalWidth(1),
                heightDimension: .absolute(max(1, total))
            )
        ) { _ in
            var y: CGFloat = 0
            return zip(sectionItems, heights).map { item, height in
                let inset: CGFloat = item.page == nil ? 0 : padding
                let frame = CGRect(
                    x: inset,
                    y: y,
                    width: containerWidth - inset * 2,
                    height: height
                )
                y += height
                return NSCollectionLayoutGroupCustomItem(frame: frame)
            }
        }

        return NSCollectionLayoutSection(group: group)
    }
}
