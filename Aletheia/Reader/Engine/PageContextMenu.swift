//
//  PageContextMenu.swift
//  Aletheia
//
//  Created by Angelo Carasig on 1/12/2026.
//

import UIKit
import VisionKit

@MainActor
final class PageContextMenu: NSObject {
    private enum Layout {
        static let emptyPreview: CGFloat = 240
    }

    private weak var cell: PageCell?
    private let imageView: UIImageView

    private var snapshot: UIImage?
    private var anchor: CGPoint?

    init(cell: PageCell, imageView: UIImageView) {
        self.cell = cell
        self.imageView = imageView
        super.init()
    }

    func reset() {
        snapshot = nil
        anchor = nil
    }
}

// MARK: - UIContextMenuInteractionDelegate

extension PageContextMenu: UIContextMenuInteractionDelegate {
    func contextMenuInteraction(
        _ interaction: UIContextMenuInteraction,
        configurationForMenuAtLocation location: CGPoint
    ) -> UIContextMenuConfiguration? {
        guard let cell, !cell.isTranslating, let page = cell.page else { return nil }
        guard !cell.liveText.hasInteractiveItem(at: location) else { return nil }

        let reload = UIAction(
            title: String(localized: "Reload Page"), image: UIImage(systemName: "arrow.clockwise")
        ) {
            [weak cell] _ in cell?.reload()
        }

        guard !imageView.isHidden, let image = imageView.image else {
            snapshot = nil
            anchor = imageView.convert(location, to: cell.contentView)
            return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { _ in
                UIMenu(children: [reload])
            }
        }

        let snapshot = cell.onCaptureSnapshot?()
        self.snapshot = snapshot
        anchor = imageView.convert(location, to: cell.contentView)

        let payload = snapshot ?? image

        return UIContextMenuConfiguration(
            identifier: nil,
            previewProvider: { SnapshotPreviewController(image: payload) },
            actionProvider: { [weak cell] _ in
                let image = UIMenu(
                    options: .displayInline,
                    preferredElementSize: .medium,
                    children: [
                        UIAction(
                            title: String(localized: "Copy"),
                            image: UIImage(systemName: "doc.on.doc")
                        ) { _ in
                            UIPasteboard.general.image = payload
                        },
                        UIAction(
                            title: String(localized: "Save"),
                            image: UIImage(systemName: "square.and.arrow.down")
                        ) { _ in
                            cell?.onSave?(payload)
                        },
                        UIAction(
                            title: String(localized: "Share"),
                            image: UIImage(systemName: "square.and.arrow.up")
                        ) { _ in
                            cell?.onShare?(payload, page)
                        },
                    ])

                let keep = UIMenu(
                    options: .displayInline,
                    children: [
                        UIAction(
                            title: String(localized: "Save to Panels"),
                            image: UIImage(systemName: "bookmark")
                        ) { _ in
                            cell?.onBookmark?(page, payload)
                        }
                    ])

                let found = cell?.translationHost.translation?.droplets(for: page).isEmpty == false
                let select = UIAction(
                    title: String(localized: "Select Text"),
                    image: UIImage(systemName: "character.cursor.ibeam")
                ) { _ in
                    cell?.selectText(on: page)
                }
                let text = UIMenu(
                    options: .displayInline,
                    children: (ImageAnalyzer.isSupported ? [select] : []) + [
                        found
                            ? UIAction(
                                title: String(localized: "Clear Text"),
                                image: UIImage(systemName: "text.badge.xmark")
                            ) { _ in
                                cell?.translationHost.translation?.remove(from: page)
                            }
                            : UIAction(
                                title: String(localized: "Find Text"),
                                image: UIImage(systemName: "text.viewfinder")
                            ) { _ in
                                cell?.attachTranslation(for: page, force: true)
                                cell?.onFindText?(page)
                            }
                    ])

                return UIMenu(
                    title: PageCopy.title(index: page.index),
                    children: [
                        image, text, keep, UIMenu(options: .displayInline, children: [reload]),
                    ])
            }
        )
    }

    func contextMenuInteraction(
        _ interaction: UIContextMenuInteraction,
        previewForHighlightingMenuWithConfiguration configuration: UIContextMenuConfiguration
    ) -> UITargetedPreview? {
        preview()
    }

    func contextMenuInteraction(
        _ interaction: UIContextMenuInteraction,
        previewForDismissingMenuWithConfiguration configuration: UIContextMenuConfiguration
    ) -> UITargetedPreview? {
        preview()
    }

    private func preview() -> UITargetedPreview? {
        guard let contentView = cell?.contentView else { return nil }

        let parameters = UIPreviewParameters()
        parameters.backgroundColor = .clear

        guard let snapshot else {
            let drawn = AspectFit.rect(for: imageView.image?.size, in: imageView.bounds)
            parameters.visiblePath = UIBezierPath(
                rect: imageView.image == nil ? pressed(in: contentView) : drawn)
            return UITargetedPreview(view: imageView, parameters: parameters)
        }

        let previewView = UIImageView(image: snapshot)
        previewView.contentMode = .scaleAspectFit
        previewView.frame = CGRect(origin: .zero, size: snapshot.size)

        let target = UIPreviewTarget(
            container: contentView, center: anchor ?? contentView.center)
        return UITargetedPreview(view: previewView, parameters: parameters, target: target)
    }

    private func pressed(in contentView: UIView) -> CGRect {
        let bounds = imageView.bounds
        let center =
            anchor.map { contentView.convert($0, to: imageView) }
            ?? CGPoint(x: bounds.midX, y: bounds.midY)
        let size = CGSize(
            width: min(bounds.width, Layout.emptyPreview),
            height: min(bounds.height, Layout.emptyPreview))
        return CGRect(
            x: center.x - size.width / 2, y: center.y - size.height / 2,
            width: size.width, height: size.height
        ).intersection(bounds)
    }
}

enum AspectFit {
    static func rect(for size: CGSize?, in bounds: CGRect) -> CGRect {
        guard let size, size.width > 0, size.height > 0 else { return bounds }

        let scale = min(bounds.width / size.width, bounds.height / size.height)
        let fitted = CGSize(width: size.width * scale, height: size.height * scale)

        return CGRect(
            x: bounds.midX - fitted.width / 2,
            y: bounds.midY - fitted.height / 2,
            width: fitted.width,
            height: fitted.height
        )
    }
}

enum PageCopy {
    static func title(index: Int) -> String {
        String(localized: "Page \(index + 1)")
    }
}

private final class SnapshotPreviewController: UIViewController {
    private let image: UIImage

    init(image: UIImage) {
        self.image = image
        super.init(nibName: nil, bundle: nil)
        preferredContentSize = image.size
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func loadView() {
        let imageView = UIImageView(image: image)
        imageView.contentMode = .scaleAspectFit
        view = imageView
    }
}
