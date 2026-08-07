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
    }

    func configure(with model: ReaderSeparatorModel) {
        contentConfiguration = UIHostingConfiguration {
            ReaderSeparatorView(model: model) { [weak self] in
                self?.onRetry?()
            }
        }
        .margins(.all, 0)
    }
}
