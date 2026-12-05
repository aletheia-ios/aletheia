//
//  ReaderController.swift
//  Aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import UIKit

@MainActor
final class ReaderController: UIViewController, ReaderCanvas {
    typealias DataSource = UICollectionViewDiffableDataSource<ReaderChapter.ID, ReaderItem>
    typealias Snapshot = NSDiffableDataSourceSnapshot<ReaderChapter.ID, ReaderItem>

    private(set) var configuration: ReaderConfiguration

    weak var events: (any ReaderControllerEvents)? {
        didSet {
            playback.events = events
            export.events = events
        }
    }

    var translation: TranslationStore?
    var separatorContent: SeparatorCell.Content?

    var translationMode: TranslationMode = .off {
        didSet {
            guard translationMode != oldValue else { return }
            applyScrolling()

            for case let cell as PageCell in collectionView?.visibleCells ?? [] {
                cell.isTranslating = translationMode.isActive
            }
        }
    }

    var visiblePages: Set<ReaderPage> {
        Set((collectionView?.visibleCells ?? []).compactMap { ($0 as? PageCell)?.page })
    }

    var landing: ReaderImage.Landing {
        guard isViewLoaded else { return ReaderImage.Landing() }
        let urls = visiblePages.map(\.url)
        return ReaderImage.Landing(urls: urls, width: pageWidth, scale: pageScale)
    }

    private var collectionView: UICollectionView!
    private var dataSource: DataSource!
    private lazy var prefetcher = PagePrefetcher(
        count: configuration.prefetchCount, width: pageWidth, scale: pageScale)
    private let keeper = PositionKeeper()
    private let playback = ReaderPlayback()
    private let export = PageExport()
    private let pageLog = PageLog()

    private var content = ReaderContent()
    private var proximity = ChapterProximity()
    private var cells = ReaderCells()

    private var isZoomed = false
    private var lastReportedPage: ReaderPage?
    private var bypassingCache: Set<URL> = []
    private var settledAdvance = false

    init(configuration: ReaderConfiguration) {
        self.configuration = configuration
        super.init(nibName: nil, bundle: nil)
        keeper.measuring = { [unowned self] in self.measure() }
        keeper.settled = { [unowned self] in self.reportVisiblePage() }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        buildCollectionView()
        dataSource = ReaderCells.dataSource(
            for: collectionView,
            page: { [weak self] cell, page in self?.wirePage(cell, page: page) },
            separator: { [weak self] cell, boundary in
                guard let self else { return }
                cells.wireSeparator(
                    cell, boundary: boundary, content: separatorContent, events: events)
            }
        )

        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (self: Self, _) in
            self.keeper.begin()
            self.refreshSeparatorExtents()
            self.collectionView.collectionViewLayout.invalidateLayout()
            self.keeper.end()
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        collectionView.frame = view.bounds
        prefetcher.configure(count: configuration.prefetchCount, width: pageWidth, scale: pageScale)
        configureImageCache()

        applyScrolling()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        pageLog.flushToLog()
    }

    // MARK: Content

    func setOrder(_ value: [ReaderChapter.ID]) {
        content.setOrder(value)
    }

    func bypassCache(for chapterPages: [ReaderPage]) {
        bypassingCache.formUnion(chapterPages.map(\.url))
    }

    func apply(_ chapterPages: [ReaderPage], for chapter: ReaderChapter.ID) async {
        guard content.accepts(chapterPages, for: chapter) else { return }

        keeper.begin()
        defer { keeper.end() }

        content.apply(chapterPages, for: chapter)
        keeper.geometry.record(sizesOf: chapterPages)
        refreshSeparatorExtents()

        await applySnapshot()
        proximity.reset()
        configureImageCache()
    }

    func remove(_ chapter: ReaderChapter.ID) async {
        guard content.contains(chapter) else { return }

        keeper.begin()
        defer { keeper.end() }

        keeper.geometry.forget(content.remove(chapter))
        cells.forget(.after(chapter))
        refreshSeparatorExtents()

        await applySnapshot()
        configureImageCache()
    }

    func stopLoading() {
        prefetcher.stop()
        for case let cell as PageCell in collectionView?.visibleCells ?? [] {
            cell.stopLoading()
        }
    }

    private func configureImageCache() {
        ReaderImage.configure(
            prefetch: configuration.prefetchCount, width: pageWidth, scale: pageScale,
            pages: content.residentPages)
    }

    func clear() async {
        keeper.begin()
        defer { keeper.end() }

        keeper.release()
        content.clear()
        keeper.geometry.reset()
        cells.forgetAll()
        await applySnapshot()
    }

    // MARK: Navigation

    func scroll(to chapter: ReaderChapter.ID, page index: Int, animated: Bool) {
        guard let chapterPages = content.pages(in: chapter), !chapterPages.isEmpty else { return }
        let item = ReaderItem.page(
            chapterPages[ChapterOrder.clamp(index, count: chapterPages.count)])

        defer { keeper.seek(to: item) }

        guard let path = dataSource.indexPath(for: item) else { return }

        collectionView.scrollToItem(at: path, at: scrollAnchor, animated: animated)
    }

    @discardableResult
    func advance(by pages: Int) -> Bool {
        if isZoomed {
            for case let cell as PageCell in collectionView.visibleCells where cell.isZoomed {
                cell.zoomOut()
            }
        }

        guard
            let path = ReaderLayout.centremostPath(in: collectionView, mode: configuration.mode)
                ?? lastReportedPage.flatMap({ dataSource.indexPath(for: .page($0)) })
        else { return false }

        if configuration.mode.isContinuous {
            guard let offset = PageGeometry.nudged(from: collectionView, forward: pages > 0) else {
                return false
            }
            collectionView.setContentOffset(offset, animated: true)
            return true
        }

        guard let item = dataSource.itemIdentifier(for: path),
            let position = content.position(of: item),
            content.flat.indices.contains(position + pages),
            let path = dataSource.indexPath(for: content.flat[position + pages])
        else { return false }

        collectionView.scrollToItem(at: path, at: scrollAnchor, animated: true)
        return true
    }

    // MARK: Configuration

    func update(_ value: ReaderConfiguration) {
        let modeChanged = value.mode.resolved != configuration.mode.resolved
        let paddingChanged = value.horizontalPadding != configuration.horizontalPadding
        let prefetchChanged = value.prefetchCount != configuration.prefetchCount

        configuration = value
        playback.update(value)
        export.capturesViewport = value.mode.isContinuous
        prefetcher.configure(count: value.prefetchCount, width: pageWidth, scale: pageScale)
        configureImageCache()

        if prefetchChanged { updatePrefetch() }

        if modeChanged, playback.isRunning { playback.end() }

        guard modeChanged || paddingChanged else { return }

        keeper.flushForLayout()
        refreshSeparatorExtents()

        let anchor = lastReportedPage

        collectionView.semanticContentAttribute = ReaderLayout.semantics(for: configuration.mode)
        collectionView.setCollectionViewLayout(makeLayout(), animated: false)
        collectionView.isPagingEnabled = configuration.mode.isPaged
        collectionView.layoutIfNeeded()

        if let anchor, let path = dataSource.indexPath(for: .page(anchor)) {
            collectionView.scrollToItem(at: path, at: scrollAnchor, animated: false)
        }

        keeper.reanchor(to: anchor.map(ReaderItem.page))
    }

    // MARK: Auto-scroll

    func startAutoScroll() {
        playback.start(configuration, in: collectionView) { [weak self] in
            self?.advance(by: 1) ?? false
        }
    }

    func stopAutoScroll() { playback.stop() }

    func resetAutoAdvance() { playback.reset() }

    var isAutoScrolling: Bool { playback.isRunning }

    func pageCount(for chapter: ReaderChapter.ID) -> Int { content.pageCount(for: chapter) }

    func reloadSeparators() {
        cells.reloadSeparators(in: collectionView, dataSource: dataSource, events: events)
    }

    // MARK: Private

    private var pageWidth: CGFloat {
        max(1, view.bounds.width - configuration.horizontalPadding * 2)
    }

    private var pageScale: CGFloat { max(1, traitCollection.displayScale) }

    private var scrollAnchor: UICollectionView.ScrollPosition {
        configuration.mode.isVertical ? .top : .centeredHorizontally
    }

    private func frame(width: CGFloat? = nil) -> PageGeometry.Frame {
        .init(
            mode: configuration.mode, width: width ?? pageWidth,
            viewport: collectionView.bounds.size)
    }

    private func measure() -> PositionKeeper.Measure {
        PositionKeeper.Measure(content: content, frame: frame())
    }

    private func buildCollectionView() {
        collectionView = ReaderLayout.collectionView(
            frame: view.bounds, layout: makeLayout(), mode: configuration.mode)
        collectionView.delegate = self
        collectionView.addGestureRecognizer(
            UITapGestureRecognizer(target: self, action: #selector(handleTap)))

        view.addSubview(collectionView)
        keeper.collectionView = collectionView
        export.presenter = self
        export.view = collectionView
        export.capturesViewport = configuration.mode.isContinuous
    }

    private func makeLayout() -> UICollectionViewCompositionalLayout {
        ReaderLayout.make(
            mode: configuration.mode,
            padding: configuration.horizontalPadding,
            items: { [weak self] index in self?.content.items(inSection: index) },
            extent: { [weak self] item, width in
                guard let self else { return 0 }
                return keeper.geometry.extent(of: item, in: frame(width: width))
            }
        )
    }

    private func wirePage(_ cell: PageCell, page: ReaderPage) {
        cell.onZoomChanged = { [weak self] zoomed in self?.setZoomed(zoomed) }
        cell.onSized = { [weak self] page, size in self?.keeper.record(size, for: page) }
        cell.onEvent = { [weak self] page, event in self?.pageLog.report(event, for: page) }
        export.wire(cell)
        cell.onFindText = { [weak self] page in self?.events?.findText(on: page) }
        cell.translationHost.translation = translation
        cell.translationHost.container = self
        cell.isTranslating = translationMode.isActive
        cell.onToggleMode = { [weak self] in
            guard let translation = self?.translation else { return }
            translation.mode = translation.mode.toggled
        }
        cell.configure(
            with: page, width: pageWidth, refresh: bypassingCache.remove(page.url) != nil)
    }

    private func applySnapshot() async {
        let snapshot = content.snapshot
        keeper.checkDisplaced()
        await dataSource.apply(snapshot, animatingDifferences: false)
    }

    private func setZoomed(_ zoomed: Bool) {
        guard zoomed != isZoomed else { return }
        isZoomed = zoomed
        applyScrolling()
        if zoomed { playback.stop() }
        events?.zoomChanged(zoomed)
    }

    private func applyScrolling() {
        collectionView?.isScrollEnabled = !(translationMode == .painting || isZoomed)
    }

    private func refreshSeparatorExtents() {
        let category = traitCollection.preferredContentSizeCategory
        let events = events
        keeper.geometry.refreshSeparatorExtents(in: content.flat) { boundary in
            events?.separator(for: boundary, direction: .forward).height(for: category)
        }
    }

    @objc private func handleTap(_ gesture: UITapGestureRecognizer) {
        events?.singleTap(at: gesture.location(in: nil))
    }
}

// MARK: - UICollectionViewDelegate

extension ReaderController: UICollectionViewDelegate {
    func collectionView(
        _ collectionView: UICollectionView,
        willDisplay cell: UICollectionViewCell,
        forItemAt indexPath: IndexPath
    ) {
        (cell as? PageCell)?.appeared()

        guard case .separator(let boundary) = dataSource.itemIdentifier(for: indexPath) else {
            return
        }

        let direction = content.travelDirection(to: boundary, from: lastReportedPage)
        cells.reached(boundary, going: direction)
        cells.configureSeparator(
            cell as? SeparatorCell, boundary: boundary, direction: direction, events: events)
        events?.separatorReached(boundary, direction: direction)
    }

    func collectionView(
        _ collectionView: UICollectionView,
        didEndDisplaying cell: UICollectionViewCell,
        forItemAt indexPath: IndexPath
    ) {
        guard let cell = cell as? PageCell, let page = cell.page, let shown = cell.disappeared()
        else { return }
        pageLog.abandoned(page, shown: shown)
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        reportVisiblePage()
        checkProximity()
        updatePrefetch()
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        playback.dragBegan()
        Signposts.begin(.readerScroll)
    }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        guard !decelerate else { return }
        endScroll()
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        endScroll()
    }

    func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
        settledAdvance = true
        reportVisiblePage()
    }

    // MARK: Private

    private func endScroll() {
        Signposts.end(.readerScroll)
    }

    private func reportVisiblePage() {
        guard !keeper.isMutating else { return }
        let settled = settledAdvance
        settledAdvance = false

        guard let page = centremostPage() else { return }
        guard page != lastReportedPage || settled else { return }
        guard let index = content.index(of: page) else { return }

        lastReportedPage = page
        let origin: Origin =
            settled || collectionView.isDragging || collectionView.isDecelerating
                || playback.hasScroller
            ? .reading : .layout

        events?.visiblePageChanged(
            page, index: index, total: content.pageCount(for: page.chapter), origin: origin)
    }

    private func centremostPage() -> ReaderPage? {
        ReaderLayout.centremostPath(in: collectionView, mode: configuration.mode)
            .flatMap { dataSource.itemIdentifier(for: $0)?.page }
    }

    private func checkProximity() {
        let mode = configuration.mode
        let needed = proximity.check(
            offset: mode.axis(of: collectionView.contentOffset),
            extent: mode.axis(of: collectionView.bounds.size),
            content: mode.axis(of: collectionView.contentSize),
            threshold: configuration.preloadThreshold
        )
        for index in needed {
            events?.needsChapter(at: index)
        }
    }

    private func updatePrefetch() {
        guard !content.residentPages.isEmpty else { return }

        let visible = collectionView.indexPathsForVisibleItems
            .compactMap { dataSource.itemIdentifier(for: $0)?.page }

        guard let band = content.residentBand(of: visible, fallback: lastReportedPage) else {
            return
        }
        prefetcher.update(visible: band, in: content.residentPages, revision: content.revision)
    }
}
