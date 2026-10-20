//
//  PageCell.swift
//  aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import AVFoundation
import Kingfisher
import SwiftUI
import UIKit
import VisionKit

final class PageCell: UICollectionViewCell {
    static let reuseIdentifier = "PageCell"

    private let scrollView = UIScrollView()
    private let imageView = UIImageView()
    private let progress = PageProgressView()
    private let failure = PageFailureView()

    private var token: URL?
    private(set) var page: ReaderPage?
    private var width: CGFloat = .zero
    private var reportedZoom = false
    private(set) var outcome = Outcome.idle
    private var shownSince: Date?

    enum Outcome: String {
        case idle
        case loading
        case loaded
        case failed
        case cancelled
    }

    enum Event {
        case failed(KingfisherError)
        case oversized(CGSize)
        case reloaded
    }
    private var contextSnapshot: UIImage?
    private var contextAnchor: CGPoint?

    var onZoomChanged: ((Bool) -> Void)?
    var onSized: ((ReaderPage, CGSize) -> Void)?
    var onShare: ((UIImage, ReaderPage) -> Void)?
    var onSave: ((UIImage) -> Void)?
    var onCaptureSnapshot: (() -> UIImage?)?
    var onBookmark: ((ReaderPage, UIImage?) -> Void)?
    var onFindText: ((ReaderPage) -> Void)?
    var onEvent: ((ReaderPage, Event) -> Void)?

    var translation: TranslationStore?
    weak var container: UIViewController?

    var isTranslating = false {
        didSet {
            guard isTranslating != oldValue, isTranslating else { return }

            endSelectingText()
            if let page { attachTranslation(for: page) }
            resetZoom()
            reportedZoom = false
            onZoomChanged?(false)
        }
    }

    var onToggleMode: (() -> Void)?

    private var translationHost: UIHostingController<TranslationLayer>?

    private static let analyzer = ImageAnalyzer()
    private var liveText: ImageAnalysisInteraction?
    private var analysis: Task<Void, Never>?
    private lazy var leaveText = UITapGestureRecognizer(target: self, action: #selector(handleLeaveText))

    private enum Layout {
        static let minimumZoom: CGFloat = 1
        static let maximumZoom: CGFloat = 4
        static let doubleTapZoom: CGFloat = 2.5
        static let emptyPreview: CGFloat = 240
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
        outcome = .idle
        shownSince = nil
        reportedZoom = false
        contextSnapshot = nil
        contextAnchor = nil
        endSelectingText()
        resetZoom()
        setFailure(nil)
        progress.end()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        scrollView.frame = contentView.bounds

        defer { translationHost?.view.frame = fittedImageRect() }

        guard !scrollView.isZooming, !scrollView.isZoomBouncing else { return }
        guard scrollView.zoomScale <= Layout.minimumZoom else { return }
        resetZoom()
    }

    func configure(with page: ReaderPage, width: CGFloat, refresh: Bool = false) {
        self.page = page
        self.width = width
        self.token = page.url
        outcome = .loading

        imageView.isAccessibilityElement = true
        imageView.accessibilityTraits = .image
        imageView.accessibilityLabel = String(localized: "Page \(page.index + 1)")
        imageView.accessibilityIdentifier = "reader.page"

        attachTranslation(for: page)

        setFailure(nil)
        progress.begin()

        imageView.kf.setImage(
            with: page.url,
            options: ReaderImage.options(
                headers: page.headers,
                width: width,
                scale: traitCollection.displayScale,
                refresh: refresh
            ),
            progressBlock: { [weak self] received, total in
                guard let self, self.token == page.url else { return }
                self.progress.update(received: received, total: total)
            }
        ) { [weak self] result in
            guard let self, self.token == page.url else { return }

            self.progress.end()

            switch result {
            case .success(let value):
                let pixels = CGSize(
                    width: value.image.size.width * value.image.scale,
                    height: value.image.size.height * value.image.scale)
                if max(pixels.width, pixels.height) > PageDownsampler.texture {
                    self.onEvent?(page, .oversized(pixels))
                    self.imageView.image = nil
                    guard !refresh else {
                        self.outcome = .failed
                        self.setFailure(.tooLarge)
                        return
                    }
                    self.configure(with: page, width: width, refresh: true)
                    return
                }
                Signposts.end(.readerFirstPage)
                self.imageView.accessibilityIdentifier = "reader.page.loaded"
                self.outcome = .loaded
                self.setFailure(nil)
                self.onSized?(page, value.image.size)
                self.setNeedsLayout()
            case .failure(let error):
                switch Self.response(to: error, refreshed: refresh) {
                case .cancelled:
                    self.outcome = .cancelled
                case .superseded:
                    return
                case .refetch:
                    self.configure(with: page, width: width, refresh: true)
                case .fail:
                    self.outcome = .failed
                    self.onEvent?(page, .failed(error))
                    self.setFailure(ReaderPageError(error))
                }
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
        failure.onRetry = { [weak self] in self?.reload() }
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
            failure.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
        ])
    }

    private func attachTranslation(for page: ReaderPage, force: Bool = false) {
        guard let translation else { return }
        guard force || translationHost != nil || isTranslating
            || !translation.droplets(for: page).isEmpty
        else { return }

        let layer = TranslationLayer(page: page, store: translation) { [weak self] in
            self?.imageView.image
        }

        if let translationHost {
            translationHost.rootView = layer
        } else {
            let host = UIHostingController(rootView: layer)
            host.view.backgroundColor = .clear
            host.safeAreaRegions = []

            container?.addChild(host)
            imageView.addSubview(host.view)
            host.didMove(toParent: container)

            translationHost = host
        }

        setNeedsLayout()
    }

    private func selectText(on page: ReaderPage) {
        guard let image = imageView.image else { return }

        analysis?.cancel()
        analysis = Task { [weak self] in
            let configuration = ImageAnalyzer.Configuration([.text])
            guard let result = try? await Self.analyzer.analyze(image, configuration: configuration),
                !Task.isCancelled, let self, self.page == page
            else { return }

            let interaction = liveText ?? ImageAnalysisInteraction()
            interaction.delegate = self
            interaction.preferredInteractionTypes = .textSelection
            interaction.isSupplementaryInterfaceHidden = true
            interaction.analysis = result
            if liveText == nil {
                imageView.addInteraction(interaction)
                imageView.addGestureRecognizer(leaveText)
            }
            liveText = interaction
            interaction.selectableItemsHighlighted = true
        }
    }

    private func endSelectingText() {
        analysis?.cancel()
        analysis = nil
        guard let liveText else { return }
        imageView.removeInteraction(liveText)
        imageView.removeGestureRecognizer(leaveText)
        self.liveText = nil
    }

    @objc private func handleLeaveText(_ gesture: UITapGestureRecognizer) {
        guard liveText?.hasInteractiveItem(at: gesture.location(in: imageView)) == false else { return }
        endSelectingText()
    }

    private func fittedImageRect() -> CGRect {
        guard let size = imageView.image?.size, size.width > 0, size.height > 0 else {
            return imageView.bounds
        }

        return AVMakeRect(aspectRatio: size, insideRect: imageView.bounds)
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

    var isZoomed: Bool {
        scrollView.zoomScale > Layout.minimumZoom
    }

    func zoomOut() {
        resetZoom()
    }

    func step(forward: Bool, rightToLeft: Bool, factor: CGFloat) -> Bool {
        guard
            let next = Self.step(
                from: scrollView.contentOffset,
                content: scrollView.contentSize,
                viewport: scrollView.bounds.size,
                forward: forward,
                rightToLeft: rightToLeft,
                factor: factor
            )
        else { return false }

        scrollView.setContentOffset(next, animated: true)
        return true
    }

    enum FailureResponse: Equatable {
        case cancelled
        case superseded
        case refetch
        case fail
    }

    static func response(to error: KingfisherError, refreshed: Bool) -> FailureResponse {
        if error.isTaskCancelled { return .cancelled }
        if error.isNotCurrentTask { return .superseded }
        if case .cacheError(reason: .imageNotExisting) = error, !refreshed { return .refetch }
        return .fail
    }

    static func step(
        from offset: CGPoint,
        content: CGSize,
        viewport: CGSize,
        forward: Bool,
        rightToLeft: Bool,
        factor: CGFloat
    ) -> CGPoint? {
        let maxX = max(0, content.width - viewport.width)
        let maxY = max(0, content.height - viewport.height)
        let stepX = viewport.width * factor
        let stepY = viewport.height * factor
        let slack: CGFloat = 1

        var along = rightToLeft ? maxX - offset.x : offset.x
        var y = offset.y

        if forward {
            if along < maxX - slack {
                along = min(along + stepX, maxX)
            } else if y < maxY - slack {
                y = min(y + stepY, maxY)
                along = 0
            } else {
                return nil
            }
        } else {
            if along > slack {
                along = max(along - stepX, 0)
            } else if y > slack {
                y = max(y - stepY, 0)
                along = maxX
            } else {
                return nil
            }
        }

        return CGPoint(x: rightToLeft ? maxX - along : along, y: y)
    }

    private func reload() {
        guard let page else { return }
        onEvent?(page, .reloaded)
        imageView.image = nil
        configure(with: page, width: width, refresh: true)
    }

    func appeared() {
        shownSince = .now
    }

    func disappeared() -> (seconds: TimeInterval, outcome: Outcome)? {
        defer { shownSince = nil }
        return shownSince.map { (Date.now.timeIntervalSince($0), outcome) }
    }

    @objc private func handleDoubleTap(_ gesture: UITapGestureRecognizer) {
        guard !imageView.isHidden else { return }

        guard !isTranslating else {
            onToggleMode?()
            return
        }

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
        scrollView.isScrollEnabled = zoomed && !isTranslating

        guard zoomed != reportedZoom else { return }
        reportedZoom = zoomed
        onZoomChanged?(zoomed)
    }

    func scrollViewDidEndZooming(
        _ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat
    ) {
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
        guard !isTranslating, let page else { return nil }
        guard liveText?.hasInteractiveItem(at: location) != true else { return nil }

        let reload = UIAction(title: "Reload Page", image: UIImage(systemName: "arrow.clockwise")) {
            [weak self] _ in self?.reload()
        }

        guard !imageView.isHidden, let image = imageView.image else {
            contextSnapshot = nil
            contextAnchor = imageView.convert(location, to: contentView)
            return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { _ in
                UIMenu(children: [reload])
            }
        }

        let snapshot = onCaptureSnapshot?()
        contextSnapshot = snapshot
        contextAnchor = imageView.convert(location, to: contentView)

        let payload = snapshot ?? image

        return UIContextMenuConfiguration(
            identifier: nil,
            previewProvider: { SnapshotPreviewController(image: payload) }
        ) { [weak self] _ in
            let image = UIMenu(
                options: .displayInline,
                preferredElementSize: .medium,
                children: [
                    UIAction(title: "Copy", image: UIImage(systemName: "doc.on.doc")) { _ in
                        UIPasteboard.general.image = payload
                    },
                    UIAction(title: "Save", image: UIImage(systemName: "square.and.arrow.down")) { _ in
                        self?.onSave?(payload)
                    },
                    UIAction(title: "Share", image: UIImage(systemName: "square.and.arrow.up")) { _ in
                        self?.onShare?(payload, page)
                    },
                ])

            let keep = UIMenu(
                options: .displayInline,
                children: [
                    UIAction(title: "Save to Panels", image: UIImage(systemName: "bookmark")) { _ in
                        self?.onBookmark?(page, payload)
                    }
                ])

            let found = self?.translation?.droplets(for: page).isEmpty == false
            let select = UIAction(title: "Select Text", image: UIImage(systemName: "character.cursor.ibeam")) { _ in
                self?.selectText(on: page)
            }
            let text = UIMenu(
                options: .displayInline,
                children: (ImageAnalyzer.isSupported ? [select] : []) + [
                    found
                        ? UIAction(title: "Clear Text", image: UIImage(systemName: "text.badge.xmark")) { _ in
                            self?.translation?.remove(from: page)
                        }
                        : UIAction(title: "Find Text", image: UIImage(systemName: "text.viewfinder")) { _ in
                            self?.attachTranslation(for: page, force: true)
                            self?.onFindText?(page)
                        }
                ])

            return UIMenu(
                title: "Page \(page.index + 1)",
                children: [image, text, keep, UIMenu(options: .displayInline, children: [reload])])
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

        guard let contextSnapshot else {
            parameters.visiblePath = UIBezierPath(rect: imageView.image == nil ? pressed : drawn)
            return UITargetedPreview(view: imageView, parameters: parameters)
        }

        let previewView = UIImageView(image: contextSnapshot)
        previewView.contentMode = .scaleAspectFit
        previewView.frame = CGRect(origin: .zero, size: contextSnapshot.size)

        let target = UIPreviewTarget(
            container: contentView, center: contextAnchor ?? contentView.center)
        return UITargetedPreview(view: previewView, parameters: parameters, target: target)
    }

    private var pressed: CGRect {
        let bounds = imageView.bounds
        let center = contextAnchor.map { contentView.convert($0, to: imageView) }
            ?? CGPoint(x: bounds.midX, y: bounds.midY)
        let size = CGSize(
            width: min(bounds.width, Layout.emptyPreview),
            height: min(bounds.height, Layout.emptyPreview))
        return CGRect(
            x: center.x - size.width / 2, y: center.y - size.height / 2,
            width: size.width, height: size.height
        ).intersection(bounds)
    }

    private var drawn: CGRect {
        let bounds = imageView.bounds
        guard let size = imageView.image?.size, size.width > 0, size.height > 0 else {
            return bounds
        }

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

extension PageCell: ImageAnalysisInteractionDelegate {
    func interaction(
        _ interaction: ImageAnalysisInteraction, highlightSelectedItemsDidChange highlightSelectedItems: Bool
    ) {
        guard !highlightSelectedItems, !interaction.hasActiveTextSelection else { return }
        endSelectingText()
    }

    func textSelectionDidChange(_ interaction: ImageAnalysisInteraction) {
        guard !interaction.selectableItemsHighlighted, !interaction.hasActiveTextSelection else { return }
        endSelectingText()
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
