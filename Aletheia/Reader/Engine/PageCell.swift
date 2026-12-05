//
//  PageCell.swift
//  Aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import Kingfisher
import UIKit

final class PageCell: UICollectionViewCell {
    static let reuseIdentifier = "PageCell"

    private let scrollView = UIScrollView()
    private let imageView = UIImageView()
    private let progress = PageProgressView()
    private let failure = PageFailureView()

    private(set) var page: ReaderPage?
    private var width: CGFloat = .zero
    private var reportedZoom = false
    private var shownSince: Date?

    var outcome: Outcome { loader.outcome }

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

    var onZoomChanged: ((Bool) -> Void)?
    var onSized: ((ReaderPage, CGSize) -> Void)?
    var onShare: ((UIImage, ReaderPage) -> Void)?
    var onSave: ((UIImage) -> Void)?
    var onCaptureSnapshot: (() -> UIImage?)?
    var onBookmark: ((ReaderPage, UIImage?) -> Void)?
    var onFindText: ((ReaderPage) -> Void)?
    var onEvent: ((ReaderPage, Event) -> Void)?
    var onToggleMode: (() -> Void)?

    private(set) lazy var translationHost = PageTranslationHost(imageView: imageView)
    private(set) lazy var liveText = PageLiveText(imageView: imageView)
    private lazy var loader = PageImageLoader(cell: self, imageView: imageView, progress: progress)
    private lazy var menu = PageContextMenu(cell: self, imageView: imageView)

    var isTranslating = false {
        didSet {
            guard isTranslating != oldValue, isTranslating else { return }

            liveText.end()
            if let page { attachTranslation(for: page) }
            resetZoom()
            reportedZoom = false
            onZoomChanged?(false)
        }
    }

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

        loader.reset()
        page = nil
        shownSince = nil
        reportedZoom = false
        menu.reset()
        liveText.end()
        resetZoom()
        setFailure(nil)
        progress.end()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        scrollView.frame = contentView.bounds

        defer { translationHost.layout() }

        guard !scrollView.isZooming, !scrollView.isZoomBouncing else { return }
        guard scrollView.zoomScale <= Layout.minimumZoom else { return }
        resetZoom()
    }

    func stopLoading() {
        loader.stop()
    }

    func configure(with page: ReaderPage, width: CGFloat, refresh: Bool = false) {
        self.page = page
        self.width = width

        loader.begin(page)
        attachTranslation(for: page)
        loader.load(page, width: width, refresh: refresh)
    }

    var isZoomed: Bool {
        scrollView.zoomScale > Layout.minimumZoom
    }

    func zoomOut() {
        resetZoom()
    }

    func reload() {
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

    func setFailure(_ error: ReaderPageError?) {
        if let error { failure.configure(with: error) }
        failure.isHidden = error == nil
        imageView.isHidden = error != nil
    }

    func attachTranslation(for page: ReaderPage, force: Bool = false) {
        guard translationHost.attach(for: page, translating: isTranslating, force: force) else {
            return
        }
        setNeedsLayout()
    }

    func selectText(on page: ReaderPage) {
        liveText.select(on: page) { [weak self] in self?.page }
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

        imageView.addInteraction(UIContextMenuInteraction(delegate: menu))

        NSLayoutConstraint.activate([
            progress.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            progress.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            failure.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            failure.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            failure.topAnchor.constraint(equalTo: contentView.topAnchor),
            failure.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
        ])
    }

    private func resetZoom() {
        scrollView.setZoomScale(Layout.minimumZoom, animated: false)
        imageView.frame = CGRect(origin: .zero, size: scrollView.bounds.size)
        scrollView.contentSize = scrollView.bounds.size
        scrollView.contentOffset = .zero
        scrollView.isScrollEnabled = false
    }

    @objc private func handleDoubleTap(_ gesture: UITapGestureRecognizer) {
        guard !imageView.isHidden else { return }

        guard !isTranslating else {
            onToggleMode?()
            return
        }

        if isZoomed {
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
        let zoomed = isZoomed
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
