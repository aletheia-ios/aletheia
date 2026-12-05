//
//  PageTranslationHost.swift
//  Aletheia
//
//  Created by Angelo Carasig on 1/12/2026.
//

import SwiftUI
import UIKit

@MainActor
final class PageTranslationHost {
    var translation: TranslationStore?
    weak var container: UIViewController?

    private let imageView: UIImageView
    private var host: UIHostingController<TranslationLayer>?

    init(imageView: UIImageView) {
        self.imageView = imageView
    }

    func attach(for page: ReaderPage, translating: Bool, force: Bool) -> Bool {
        guard let translation else { return false }
        guard
            force || host != nil || translating
                || !translation.droplets(for: page).isEmpty
        else { return false }

        let layer = TranslationLayer(page: page, store: translation) { [weak imageView] in
            imageView?.image
        }

        if let host {
            host.rootView = layer
        } else {
            let host = UIHostingController(rootView: layer)
            host.view.backgroundColor = .clear
            host.safeAreaRegions = []

            container?.addChild(host)
            imageView.addSubview(host.view)
            host.didMove(toParent: container)

            self.host = host
        }

        return true
    }

    func layout() {
        host?.view.frame = AspectFit.rect(for: imageView.image?.size, in: imageView.bounds)
    }
}
