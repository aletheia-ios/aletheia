//
//  ReaderCells.swift
//  Aletheia
//
//  Created by Angelo Carasig on 1/12/2026.
//

import UIKit

@MainActor
struct ReaderCells {
    private var directions: [ReaderBoundary: ReadingDirection] = [:]

    static func register(in collectionView: UICollectionView) {
        collectionView.register(PageCell.self, forCellWithReuseIdentifier: PageCell.reuseIdentifier)
        collectionView.register(
            SeparatorCell.self, forCellWithReuseIdentifier: SeparatorCell.reuseIdentifier)
    }

    static func dataSource(
        for collectionView: UICollectionView,
        page: @escaping (PageCell, ReaderPage) -> Void,
        separator: @escaping (SeparatorCell, ReaderBoundary) -> Void
    ) -> ReaderController.DataSource {
        ReaderController.DataSource(collectionView: collectionView) {
            collectionView, indexPath, item in
            switch item {
            case .page(let model):
                let cell = collectionView.dequeueReusableCell(
                    withReuseIdentifier: PageCell.reuseIdentifier,
                    for: indexPath
                )
                if let cell = cell as? PageCell { page(cell, model) }
                return cell

            case .separator(let boundary):
                let cell = collectionView.dequeueReusableCell(
                    withReuseIdentifier: SeparatorCell.reuseIdentifier,
                    for: indexPath
                )
                if let cell = cell as? SeparatorCell { separator(cell, boundary) }
                return cell
            }
        }
    }

    mutating func reached(_ boundary: ReaderBoundary, going direction: ReadingDirection) {
        directions[boundary] = direction
    }

    mutating func forget(_ boundary: ReaderBoundary) {
        directions[boundary] = nil
    }

    mutating func forgetAll() {
        directions.removeAll()
    }

    func wireSeparator(
        _ cell: SeparatorCell,
        boundary: ReaderBoundary,
        content: SeparatorCell.Content?,
        events: (any ReaderControllerEvents)?
    ) {
        cell.content = content
        configureSeparator(cell, boundary: boundary, events: events)
        cell.actions = SeparatorCell.Actions(
            retry: { [weak events] in events?.separatorRetry(boundary) },
            retryTracker: { [weak events] service in
                events?.separatorRetryTracker(boundary, service: service)
            },
            complete: { [weak events] in events?.separatorComplete() },
            explainGap: { [weak events] gap in events?.separatorGap(gap) }
        )
    }

    func configureSeparator(
        _ cell: SeparatorCell?,
        boundary: ReaderBoundary,
        direction: ReadingDirection? = nil,
        events: (any ReaderControllerEvents)?
    ) {
        guard let cell,
            let model = events?.separator(
                for: boundary, direction: direction ?? directions[boundary] ?? .forward)
        else { return }
        cell.configure(with: model)
    }

    func reloadSeparators(
        in collectionView: UICollectionView,
        dataSource: ReaderController.DataSource,
        events: (any ReaderControllerEvents)?
    ) {
        for path in collectionView.indexPathsForVisibleItems {
            guard case .separator(let boundary) = dataSource.itemIdentifier(for: path) else {
                continue
            }
            configureSeparator(
                collectionView.cellForItem(at: path) as? SeparatorCell,
                boundary: boundary,
                events: events
            )
        }
    }
}
