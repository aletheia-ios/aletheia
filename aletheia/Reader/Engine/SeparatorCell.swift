//
//  SeparatorCell.swift
//  aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import SwiftUI
import UIKit

final class SeparatorCell: UICollectionViewCell {
    static let reuseIdentifier = "SeparatorCell"

    var onRetry: (() -> Void)?
    var onRetryTracker: ((String) -> Void)?
    var onComplete: (() -> Void)?
    var onExplainGap: ((ReaderSeparatorModel.Gap) -> Void)?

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
        onRetry = nil
        onRetryTracker = nil
        onComplete = nil
        onExplainGap = nil
    }

    func configure(with model: ReaderSeparatorModel) {
        contentConfiguration = UIHostingConfiguration {
            ReaderSeparatorView(
                model: model,
                onRetry: { [weak self] in self?.onRetry?() },
                onRetryTracker: { [weak self] service in self?.onRetryTracker?(service) },
                onComplete: { [weak self] in self?.onComplete?() },
                onExplainGap: { [weak self] gap in self?.onExplainGap?(gap) }
            )
        }
        .margins(.all, 0)
    }
}
