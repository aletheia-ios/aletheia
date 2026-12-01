//
//  SeparatorCell.swift
//  Aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import UIKit

final class SeparatorCell: UICollectionViewCell {
    static let reuseIdentifier = "SeparatorCell"

    typealias Content = @MainActor (ReaderSeparatorModel, Actions) -> any UIContentConfiguration

    struct Actions {
        var retry: () -> Void = {}
        var retryTracker: (String) -> Void = { _ in }
        var complete: () -> Void = {}
        var explainGap: (ReaderSeparatorModel.Gap) -> Void = { _ in }
    }

    var content: Content?
    var actions = Actions()

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.backgroundColor = .clear
        backgroundColor = .clear
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        contentConfiguration = nil
        actions = Actions()
    }

    func configure(with model: ReaderSeparatorModel) {
        guard let content else { return }
        contentConfiguration = content(
            model,
            Actions(
                retry: { [weak self] in self?.actions.retry() },
                retryTracker: { [weak self] service in self?.actions.retryTracker(service) },
                complete: { [weak self] in self?.actions.complete() },
                explainGap: { [weak self] gap in self?.actions.explainGap(gap) }
            )
        )
    }
}
