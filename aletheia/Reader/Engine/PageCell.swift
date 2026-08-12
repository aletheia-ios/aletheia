//
//  PageCell.swift
//  aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import UIKit
import Kingfisher

final class PageCell: UICollectionViewCell {
    static let reuseIdentifier = "PageCell"

    private let scrollView = UIScrollView()
    private let imageView = UIImageView()
    private let progress = PageProgressView()
    private let failure = PageFailureView()

    private var token: URL?
    private var page: ReaderPage?
    private var width: CGFloat = .zero
    private var reportedZoom = false

    var onZoomChanged: ((Bool) -> Void)?
    var onSized: ((ReaderPage, CGSize) -> Void)?
    var onRetry: ((ReaderPage) -> Void)?

    private enum Layout {
        static let minimumZoom: CGFloat = 1
        static let maximumZoom: CGFloat = 4
        static let doubleTapZoom: CGFloat = 2.5
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        build()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func prepareForReuse() {
        super.prepareForReuse()

        imageView.kf.cancelDownloadTask()
        imageView.image = nil
        token = nil
        page = nil
        reportedZoom = false
        resetZoom()
        setFailure(nil)
        progress.end()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        scrollView.frame = contentView.bounds

        guard !scrollView.isZooming, !scrollView.isZoomBouncing else { return }
        guard scrollView.zoomScale <= Layout.minimumZoom else { return }
        resetZoom()
    }

    func configure(with page: ReaderPage, width: CGFloat) {
        self.page = page
        self.width = width
        self.token = page.url

        setFailure(nil)
        progress.begin()

        imageView.kf.setImage(
            with: page.url,
            options: ReaderImage.options(
                headers: page.headers,
                width: width,
                scale: traitCollection.displayScale
            ),
            progressBlock: { [weak self] received, total in
                guard let self, self.token == page.url else { return }
                self.progress.update(received: received, total: total)
            }
        ) { [weak self] result in
            guard let self, self.token == page.url else { return }

            self.progress.end()

            switch result {
            case let .success(value):
                self.setFailure(nil)
                self.onSized?(page, value.image.size)
            case let .failure(error):
                guard !error.isTaskCancelled else { return }
                self.setFailure(ReaderPageError(error))
            }
        }
    }

    // MARK: Private

    private func build() {
        contentView.backgroundColor = .clear

        scrollView.delegate = self
        scrollView.minimumZoomScale = Layout.minimumZoom
        scrollView.maximumZoomScale = Layout.maximumZoom
        scrollView.showsVerticalScrollIndicator = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.bouncesZoom = true
        scrollView.isScrollEnabled = false
        scrollView.contentInsetAdjustmentBehavior = .never

        scrollView.transfersHorizontalScrollingToParent = false
        scrollView.transfersVerticalScrollingToParent = false
        scrollView.contentAlignmentPoint = CGPoint(x: 0.5, y: 0.5)

        imageView.contentMode = .scaleAspectFit
        imageView.isUserInteractionEnabled = true

        contentView.addSubview(scrollView)
        scrollView.addSubview(imageView)

        progress.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(progress)

        failure.translatesAutoresizingMaskIntoConstraints = false
        failure.onRetry = { [weak self] in self?.retry() }
        contentView.addSubview(failure)

        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap))
        doubleTap.numberOfTapsRequired = 2
        imageView.addGestureRecognizer(doubleTap)

        imageView.addInteraction(UIContextMenuInteraction(delegate: self))

        NSLayoutConstraint.activate([
            progress.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            progress.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            failure.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            failure.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            failure.topAnchor.constraint(equalTo: contentView.topAnchor),
            failure.bottomAnchor.constraint(equalTo: contentView.bottomAnchor)
        ])
    }

    private func setFailure(_ error: ReaderPageError?) {
        if let error { failure.configure(with: error) }
        failure.isHidden = error == nil
        imageView.isHidden = error != nil
    }

    private func resetZoom() {
        scrollView.setZoomScale(Layout.minimumZoom, animated: false)
        imageView.frame = CGRect(origin: .zero, size: scrollView.bounds.size)
        scrollView.contentSize = scrollView.bounds.size
        scrollView.contentOffset = .zero
        scrollView.isScrollEnabled = false
    }

    private func retry() {
        guard let page else { return }
        configure(with: page, width: width)
        onRetry?(page)
    }

    @objc private func handleDoubleTap(_ gesture: UITapGestureRecognizer) {
        guard !imageView.isHidden else { return }

        if scrollView.zoomScale > Layout.minimumZoom {
            scrollView.setZoomScale(Layout.minimumZoom, animated: true)
            return
        }

        let point = gesture.location(in: imageView)
        let size = CGSize(
            width: scrollView.bounds.width / Layout.doubleTapZoom,
            height: scrollView.bounds.height / Layout.doubleTapZoom
        )
        scrollView.zoom(
            to: CGRect(
                x: point.x - size.width / 2,
                y: point.y - size.height / 2,
                width: size.width,
                height: size.height
            ),
            animated: true
        )
    }
}

// MARK: - UIScrollViewDelegate

extension PageCell: UIScrollViewDelegate {
    func viewForZooming(in scrollView: UIScrollView) -> UIView? {
        imageView
    }

    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        let zoomed = scrollView.zoomScale > Layout.minimumZoom
        scrollView.isScrollEnabled = zoomed

        guard zoomed != reportedZoom else { return }
        reportedZoom = zoomed
        onZoomChanged?(zoomed)
    }

    func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) {
        guard scale <= Layout.minimumZoom else { return }
        resetZoom()
    }
}

// MARK: - UIContextMenuInteractionDelegate

extension PageCell: UIContextMenuInteractionDelegate {
    func contextMenuInteraction(
        _ interaction: UIContextMenuInteraction,
        configurationForMenuAtLocation location: CGPoint
    ) -> UIContextMenuConfiguration? {
        guard !imageView.isHidden, let image = imageView.image else { return nil }

        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            UIMenu(children: [
                UIAction(title: "Copy", image: UIImage(systemName: "doc.on.doc")) { _ in
                    UIPasteboard.general.image = image
                },
                UIAction(title: "Save to Photos", image: UIImage(systemName: "square.and.arrow.down")) { _ in
                    UIImageWriteToSavedPhotosAlbum(image, nil, nil, nil)
                },
                UIAction(title: "Share", image: UIImage(systemName: "square.and.arrow.up")) { _ in
                    self?.share(image)
                }
            ])
        }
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

    private func preview() -> UITargetedPreview {
        let parameters = UIPreviewParameters()
        parameters.backgroundColor = .clear
        parameters.visiblePath = UIBezierPath(rect: drawn)
        return UITargetedPreview(view: imageView, parameters: parameters)
    }

    private var drawn: CGRect {
        let bounds = imageView.bounds
        guard let size = imageView.image?.size, size.width > 0, size.height > 0 else { return bounds }

        let scale = min(bounds.width / size.width, bounds.height / size.height)
        let fitted = CGSize(width: size.width * scale, height: size.height * scale)

        return CGRect(
            x: bounds.midX - fitted.width / 2,
            y: bounds.midY - fitted.height / 2,
            width: fitted.width,
            height: fitted.height
        )
    }

    private func share(_ image: UIImage) {
        var responder: UIResponder? = next
        while let current = responder, !(current is UIViewController) {
            responder = current.next
        }
        guard let controller = responder as? UIViewController else { return }

        let activity = UIActivityViewController(activityItems: [image], applicationActivities: nil)
        activity.popoverPresentationController?.sourceView = imageView
        activity.popoverPresentationController?.sourceRect = drawn
        controller.present(activity, animated: true)
    }
}
