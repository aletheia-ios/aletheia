//
//  ReaderController.swift
//  aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import Photos
import UIKit

@MainActor
final class ReaderController: UIViewController {
    typealias DataSource = UICollectionViewDiffableDataSource<ReaderChapter.ID, ReaderItem>
    typealias Snapshot = NSDiffableDataSourceSnapshot<ReaderChapter.ID, ReaderItem>

    enum Position {
        case start
        case end
    }

    enum Origin {
        case reading
        case layout
    }

    private enum Nudge {
        static let factor: CGFloat = 0.9
    }

    private(set) var configuration: ReaderConfiguration

    var translation: TranslationStore?

    var translationMode: TranslationMode = .off {
        didSet {
            guard translationMode != oldValue else { return }
            applyScrolling()

            for case let cell as PageCell in collectionView?.visibleCells ?? [] {
                cell.isTranslating = translationMode.isActive
            }
        }
    }

    var onToggleTranslationMode: (() -> Void)?

    var visiblePages: Set<ReaderPage> {
        Set((collectionView?.visibleCells ?? []).compactMap { ($0 as? PageCell)?.page })
    }

    private var collectionView: UICollectionView!
    private var dataSource: DataSource!
    private var autoScroller: AutoScroller?
    private var autoAdvancer: AutoAdvancer?
    private var prefetcher: PagePrefetcher
    private let pageLog = PageLog()

    private var order: [ReaderChapter.ID] = []
    private var slots: [ReaderChapter.ID: Int] = [:]
    private var loaded: [ReaderChapter.ID] = []
    private var pages: [ReaderChapter.ID: [ReaderPage]] = [:]
    private var sizes: [ReaderPage: CGSize] = [:]

    private var flat: [ReaderItem] = []
    private var flatPositions: [ReaderItem: Int] = [:]
    private var residentPages: [ReaderPage] = []
    private var residentPositions: [ReaderPage: Int] = [:]
    private var chapterPositions: [ReaderPage: Int] = [:]
    private var revision = 0

    private var ratios: [ReaderChapter.ID: CGFloat] = [:]
    private var samples: [ReaderChapter.ID: [CGFloat]] = [:]

    private var pendingOffsetAdjustment: CGFloat = 0

    private var separatorExtents: [ReaderBoundary: CGFloat] = [:]
    private var separatorDirections: [ReaderBoundary: ReadingDirection] = [:]

    private var pendingInvalidation = false
    private var isZoomed = false
    private var requestedNext = false
    private var requestedPrevious = false
    private var lastReportedPage: ReaderPage?
    private var bypassingCache: Set<URL> = []
    private var settledAdvance = false

    private var mutations = 0

    private struct Hold {
        let item: ReaderItem
        let fraction: CGFloat
        let position: CGFloat
        var displaced = false
    }

    private var held: Hold?

    var onVisiblePageChanged: ((ReaderPage, Int, Int, Origin) -> Void)?
    var separatorModel: ((ReaderBoundary, ReadingDirection) -> ReaderSeparatorModel)?
    var onSeparatorReached: ((ReaderBoundary, ReadingDirection) -> Void)?
    var onSeparatorRetry: ((ReaderBoundary) -> Void)?
    var onSeparatorRetryTracker: ((ReaderBoundary, String) -> Void)?
    var onSeparatorComplete: (() -> Void)?
    var onSeparatorGap: ((ReaderSeparatorModel.Gap) -> Void)?
    var onNeedsChapter: ((Position) -> Void)?
    var onSingleTap: ((CGPoint) -> Void)?
    var onZoomChanged: ((Bool) -> Void)?
    var onScrollingChanged: ((Bool) -> Void)?
    var onAutoScrollEnded: (() -> Void)?
    var onAutoAdvanceProgress: ((Double) -> Void)?
    var onCanContinue: (() -> Bool)?
    var shareCaption: ((ReaderChapter.ID) -> (title: String, subtitle: String)?)?
    var onSaved: ((Result<Void, Error>) -> Void)?
    var onBookmark: ((ReaderPage, UIImage?) -> Void)?
    var onFindText: ((ReaderPage) -> Void)?

    init(configuration: ReaderConfiguration) {
        self.configuration = configuration
        self.prefetcher = PagePrefetcher(count: configuration.prefetchCount, width: .zero, scale: 1)
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        buildCollectionView()
        buildDataSource()

        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (self: Self, _) in
            self.beginMutation()
            self.refreshSeparatorExtents()
            self.collectionView.collectionViewLayout.invalidateLayout()
            self.endMutation()
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        collectionView.frame = view.bounds
        prefetcher.configure(count: configuration.prefetchCount, width: pageWidth, scale: pageScale)

        applyScrolling()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        for line in pageLog.flush() {
            AppLog.shared.log("\(line)", category: .reader)
        }
    }

    // MARK: Content

    func setOrder(_ value: [ReaderChapter.ID]) {
        order = value
        slots = Dictionary(
            value.enumerated().map { ($0.element, $0.offset) },
            uniquingKeysWith: { first, _ in first }
        )
        rebuildIndex()
    }

    func bypassCache(for chapterPages: [ReaderPage]) {
        bypassingCache.formUnion(chapterPages.map(\.url))
    }

    func apply(_ chapterPages: [ReaderPage], for chapter: ReaderChapter.ID) async {
        guard !chapterPages.isEmpty else { return }
        guard slots[chapter] != nil else { return }
        guard !loaded.contains(chapter) else { return }

        beginMutation()
        defer { endMutation() }

        pages[chapter] = chapterPages
        loaded.append(chapter)
        loaded.sort { (slots[$0] ?? 0) < (slots[$1] ?? 0) }
        rebuildIndex()

        for page in chapterPages {
            guard let size = page.size, size.width > 0, size.height > 0 else { continue }
            sizes[page] = size
            learn(ratio: size.height / size.width, for: chapter)
        }

        refreshSeparatorExtents()

        await applySnapshot(animated: false)

        resetPreloadRequests()
    }

    func remove(_ chapter: ReaderChapter.ID) async {
        guard pages[chapter] != nil else { return }

        beginMutation()
        defer { endMutation() }

        pages[chapter]?.forEach { sizes[$0] = nil }
        pages[chapter] = nil
        loaded.removeAll { $0 == chapter }
        rebuildIndex()
        separatorExtents[.after(chapter)] = nil
        separatorDirections[.after(chapter)] = nil
        refreshSeparatorExtents()

        await applySnapshot(animated: false)
    }

    func clear() async {
        beginMutation()
        defer { endMutation() }

        held = nil

        pages.removeAll()
        sizes.removeAll()
        ratios.removeAll()
        samples.removeAll()
        loaded.removeAll()
        rebuildIndex()
        separatorExtents.removeAll()
        separatorDirections.removeAll()
        await applySnapshot(animated: false)
    }

    // MARK: Navigation

    func scroll(to chapter: ReaderChapter.ID, page index: Int, animated: Bool) {
        guard let chapterPages = pages[chapter], !chapterPages.isEmpty else { return }
        let clamped = min(max(0, index), chapterPages.count - 1)
        let item = ReaderItem.page(chapterPages[clamped])

        defer { holdSeek(to: item) }

        guard let path = dataSource.indexPath(for: item) else { return }

        collectionView.scrollToItem(
            at: path,
            at: scrollAnchor,
            animated: animated
        )
    }

    @discardableResult
    func advance(by pages: Int) -> Bool {
        if isZoomed,
            let cell = collectionView.visibleCells.lazy
                .compactMap({ $0 as? PageCell }).first(where: \.isZoomed)
        {
            let stepped = cell.step(
                forward: pages > 0,
                rightToLeft: configuration.mode.isRightToLeft,
                factor: Nudge.factor
            )
            if stepped { return true }
            cell.zoomOut()
        }

        guard
            let path = centremostPath()
                ?? lastReportedPage.flatMap({ dataSource.indexPath(for: .page($0)) })
        else { return false }

        if configuration.mode.isContinuous {
            return scrollByViewport(forward: pages > 0)
        }

        guard let item = dataSource.itemIdentifier(for: path),
            let position = flatPositions[item],
            flat.indices.contains(position + pages),
            let path = dataSource.indexPath(for: flat[position + pages])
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
        autoScroller?.setSpeed(value.autoScrollSpeed)
        autoAdvancer?.setInterval(value.autoAdvanceInterval)
        prefetcher.configure(count: value.prefetchCount, width: pageWidth, scale: pageScale)

        if prefetchChanged { updatePrefetch() }

        if modeChanged, isAutoScrolling {
            stopAutoScroll()
            onAutoScrollEnded?()
        }

        guard modeChanged || paddingChanged else { return }

        flushInvalidation()
        pendingOffsetAdjustment = 0
        refreshSeparatorExtents()

        let anchor = lastReportedPage

        applySemantics()
        collectionView.setCollectionViewLayout(makeLayout(), animated: false)
        collectionView.isPagingEnabled = configuration.mode.isPaged
        collectionView.layoutIfNeeded()

        if let anchor, let path = dataSource.indexPath(for: .page(anchor)) {
            collectionView.scrollToItem(at: path, at: scrollAnchor, animated: false)
        }

        if let anchor {
            holdSeek(to: .page(anchor))
        } else if mutations > 0 {
            held = nil
        }
    }

    // MARK: Auto-scroll

    func startAutoScroll() {
        guard autoScroller == nil, autoAdvancer == nil else { return }

        guard configuration.mode.isContinuous else {
            let advancer = AutoAdvancer(
                view: collectionView,
                interval: configuration.autoAdvanceInterval
            )
            advancer.onFire = { [weak self] in
                guard let self else { return false }
                return advance(by: 1) || onCanContinue?() == true
            }
            advancer.onProgress = { [weak self] progress in
                self?.onAutoAdvanceProgress?(progress)
            }
            advancer.onReachedEnd = { [weak self] in
                self?.stopAutoScroll()
                self?.onAutoScrollEnded?()
            }
            advancer.start()
            autoAdvancer = advancer
            return
        }

        let scroller = AutoScroller(scrollView: collectionView, speed: configuration.autoScrollSpeed)
        scroller.onReachedEnd = { [weak self] in
            self?.autoScroller = nil
            self?.onAutoScrollEnded?()
        }
        scroller.start()
        autoScroller = scroller
    }

    func stopAutoScroll() {
        autoScroller?.stop()
        autoScroller = nil
        autoAdvancer?.stop()
        autoAdvancer = nil
    }

    func resetAutoAdvance() {
        autoAdvancer?.reset()
    }

    var isAutoScrolling: Bool {
        autoScroller?.isRunning ?? autoAdvancer?.isRunning ?? false
    }

    func pageCount(for chapter: ReaderChapter.ID) -> Int {
        pages[chapter]?.count ?? 0
    }

    // MARK: Private

    private var pageWidth: CGFloat {
        max(1, view.bounds.width - configuration.horizontalPadding * 2)
    }

    private var pageScale: CGFloat {
        max(1, traitCollection.displayScale)
    }

    private var scrollAnchor: UICollectionView.ScrollPosition {
        configuration.mode.isVertical ? .top : .centeredHorizontally
    }

    private func buildCollectionView() {
        collectionView = UICollectionView(frame: view.bounds, collectionViewLayout: makeLayout())
        collectionView.backgroundColor = .clear
        collectionView.showsVerticalScrollIndicator = false
        collectionView.showsHorizontalScrollIndicator = false
        collectionView.contentInsetAdjustmentBehavior = .never
        collectionView.isPagingEnabled = configuration.mode.isPaged
        collectionView.delegate = self
        collectionView.register(PageCell.self, forCellWithReuseIdentifier: PageCell.reuseIdentifier)
        collectionView.register(
            SeparatorCell.self, forCellWithReuseIdentifier: SeparatorCell.reuseIdentifier)
        applySemantics()

        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
        collectionView.addGestureRecognizer(tap)

        view.addSubview(collectionView)
        prefetcher = PagePrefetcher(
            count: configuration.prefetchCount, width: pageWidth, scale: pageScale)
    }

    private func applySemantics() {
        collectionView.semanticContentAttribute =
            configuration.mode.isRightToLeft
            ? .forceRightToLeft
            : .forceLeftToRight
    }

    private func buildDataSource() {
        dataSource = DataSource(collectionView: collectionView) {
            [weak self] collectionView, indexPath, item in
            switch item {
            case .page(let page):
                let cell = collectionView.dequeueReusableCell(
                    withReuseIdentifier: PageCell.reuseIdentifier,
                    for: indexPath
                )
                guard let cell = cell as? PageCell, let self else { return cell }

                cell.onZoomChanged = { [weak self] zoomed in
                    self?.setZoomed(zoomed)
                }
                cell.onSized = { [weak self] page, size in
                    self?.record(size: size, for: page)
                }
                cell.onEvent = { [weak self] page, event in
                    self?.report(event, for: page)
                }
                cell.onShare = { [weak self] image, page in
                    self?.share(image, page: page)
                }
                cell.onSave = { [weak self] image in
                    self?.save(image)
                }
                cell.onCaptureSnapshot = { [weak self] in
                    guard let self, self.configuration.mode.isContinuous else { return nil }
                    return self.captureViewportSnapshot()
                }
                cell.onBookmark = { [weak self] page, snapshot in
                    self?.onBookmark?(page, snapshot)
                }
                cell.onFindText = { [weak self] page in
                    self?.onFindText?(page)
                }
                cell.translation = self.translation
                cell.container = self
                cell.isTranslating = self.translationMode.isActive
                cell.onToggleMode = { [weak self] in self?.onToggleTranslationMode?() }
                cell.configure(
                    with: page, width: self.pageWidth,
                    refresh: self.bypassingCache.remove(page.url) != nil)
                return cell

            case .separator(let boundary):
                let cell = collectionView.dequeueReusableCell(
                    withReuseIdentifier: SeparatorCell.reuseIdentifier,
                    for: indexPath
                )
                guard let cell = cell as? SeparatorCell, let self else { return cell }

                if let model = self.separatorModel?(
                    boundary, self.separatorDirections[boundary] ?? .forward)
                {
                    cell.configure(with: model)
                }
                cell.onRetry = { [weak self] in
                    self?.onSeparatorRetry?(boundary)
                }
                cell.onRetryTracker = { [weak self] service in
                    self?.onSeparatorRetryTracker?(boundary, service)
                }
                cell.onComplete = { [weak self] in
                    self?.onSeparatorComplete?()
                }
                cell.onExplainGap = { [weak self] gap in
                    self?.onSeparatorGap?(gap)
                }
                return cell
            }
        }
    }

    private func applySnapshot(animated: Bool) async {
        var snapshot = Snapshot()
        snapshot.appendSections(loaded)
        for chapter in loaded {
            snapshot.appendItems(items(for: chapter), toSection: chapter)
        }

        if var hold = held {
            let vertical = configuration.mode.isVertical
            let width = pageWidth
            let total = flat.reduce(CGFloat.zero) { $0 + extent(of: $1, width: width) }
            let viewport = vertical ? collectionView.bounds.height : collectionView.bounds.width
            let offset = vertical ? collectionView.contentOffset.y : collectionView.contentOffset.x
            if offset > max(0, total - viewport) + 1 {
                hold.displaced = true
                held = hold
            }
        }

        await dataSource.apply(snapshot, animatingDifferences: animated)
    }

    private func items(for chapter: ReaderChapter.ID) -> [ReaderItem] {
        var items: [ReaderItem] = []

        if chapter == loaded.first, chapter == order.first {
            items.append(.separator(.start))
        }

        items.append(contentsOf: (pages[chapter] ?? []).map(ReaderItem.page))
        items.append(.separator(.after(chapter)))
        return items
    }

    private func setOffsetWithoutAnimation(_ offset: CGPoint) {
        UIView.performWithoutAnimation {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            collectionView.setContentOffset(offset, animated: false)
            CATransaction.commit()
        }
    }

    private func setZoomed(_ zoomed: Bool) {
        guard zoomed != isZoomed else { return }
        isZoomed = zoomed
        applyScrolling()
        if zoomed { stopAutoScroll() }
        onZoomChanged?(zoomed)
    }

    private func applyScrolling() {
        collectionView?.isScrollEnabled = !(translationMode == .painting || isZoomed)
    }

    private func report(_ event: PageCell.Event, for page: ReaderPage) {
        let subject = "chapter \(page.chapter) page \(page.index + 1)"
        switch event {
        case .failed(let error):
            guard pageLog.record(.failed, in: page.chapter) else { return }
            AppLog.shared.log("\(subject) failed - \(error)", category: .reader)
        case .oversized(let pixels):
            guard pageLog.record(.oversized, in: page.chapter) else { return }
            AppLog.shared.log(
                "\(subject) decoded \(Int(pixels.width))x\(Int(pixels.height)), past the \(Int(PageDownsampler.texture)) texture limit",
                level: .warning, category: .reader)
        case .reloaded:
            _ = pageLog.record(.reloaded, in: page.chapter)
        }
    }

    private func record(size: CGSize, for page: ReaderPage) {
        guard size.width > 0, size.height > 0 else { return }
        guard sizes[page] != size else { return }

        guard pages[page.chapter] != nil else { return }

        guard mutations == 0 else {
            sizes[page] = size
            learn(ratio: size.height / size.width, for: page.chapter)
            pendingInvalidation = true
            return
        }

        guard configuration.mode.isContinuous else {
            sizes[page] = size
            learn(ratio: size.height / size.width, for: page.chapter)
            return
        }

        let width = pageWidth

        let target = collectionView.contentOffset.y + pendingOffsetAdjustment
        let held = anchor(at: target, in: flat, width: width)

        sizes[page] = size
        learn(ratio: size.height / size.width, for: page.chapter)

        if let held {
            let moved = position(of: held, in: flat, width: width) - target
            pendingOffsetAdjustment += moved
        }

        scheduleInvalidation()
    }

    private func scheduleInvalidation() {
        guard !pendingInvalidation else { return }
        pendingInvalidation = true

        Task { @MainActor [weak self] in
            guard let self, self.mutations == 0 else { return }
            self.flushInvalidation()
        }
    }

    private func flushInvalidation() {
        guard pendingInvalidation else { return }
        pendingInvalidation = false

        let adjustment = pendingOffsetAdjustment
        pendingOffsetAdjustment = 0

        let layout = collectionView.collectionViewLayout
        let context = FullInvalidationContext()
        context.contentOffsetAdjustment = CGPoint(x: 0, y: adjustment)
        layout.invalidateLayout(with: context)
        collectionView.layoutIfNeeded()
    }

    private func refreshSeparatorExtents() {
        var extents: [ReaderBoundary: CGFloat] = [:]
        for item in flat {
            guard case .separator(let boundary) = item else { continue }
            extents[boundary] =
                separatorModel?(boundary, .forward)
                .height(for: traitCollection.preferredContentSizeCategory)
                ?? ReaderSeparatorModel.Metrics.destination
        }
        separatorExtents = extents
    }

    private func learn(ratio: CGFloat, for chapter: ReaderChapter.ID) {
        guard ratio.isFinite, ratio > 0 else { return }

        var seen = samples[chapter, default: []]
        guard seen.count < ReaderConfiguration.Defaults.ratioSampleCap else { return }
        seen.append(ratio)
        samples[chapter] = seen

        guard seen.count >= ReaderConfiguration.Defaults.ratioSampleMinimum else { return }
        let sorted = seen.sorted()
        ratios[chapter] = sorted[sorted.count / 2]
    }

    private func extent(of item: ReaderItem, width: CGFloat) -> CGFloat {
        guard configuration.mode.isContinuous else {
            return configuration.mode.isVertical
                ? collectionView.bounds.height
                : collectionView.bounds.width
        }

        switch item {
        case .page(let page):
            return height(for: page, width: width)
        case .separator(let boundary):
            return separatorExtents[boundary] ?? ReaderSeparatorModel.Metrics.destination
        }
    }

    private func height(for page: ReaderPage, width: CGFloat) -> CGFloat {
        if let size = sizes[page], size.width > 0 {
            return width * (size.height / size.width)
        }
        return width * (ratios[page.chapter] ?? configuration.mode.fallbackPageRatio)
    }

    // MARK: Direction

    private struct ReadingPosition: Comparable {
        let slot: Int
        let index: Int

        static func < (lhs: Self, rhs: Self) -> Bool {
            lhs.slot == rhs.slot ? lhs.index < rhs.index : lhs.slot < rhs.slot
        }
    }

    private func readingPosition(of item: ReaderItem) -> ReadingPosition? {
        switch item {
        case .page(let page):
            return slots[page.chapter]
                .map { ReadingPosition(slot: $0, index: page.index) }
        case .separator(.start):
            return ReadingPosition(slot: -1, index: .max)
        case .separator(.after(let chapter)):
            return slots[chapter]
                .map { ReadingPosition(slot: $0, index: .max) }
        }
    }

    private func travelDirection(to boundary: ReaderBoundary) -> ReadingDirection {
        guard let from = lastReportedPage,
            let origin = readingPosition(of: .page(from)),
            let target = readingPosition(of: .separator(boundary))
        else { return .forward }
        return target < origin ? .backward : .forward
    }

    func reloadSeparators() {
        for path in collectionView.indexPathsForVisibleItems {
            guard case .separator(let boundary) = dataSource.itemIdentifier(for: path),
                let cell = collectionView.cellForItem(at: path) as? SeparatorCell,
                let model = separatorModel?(boundary, separatorDirections[boundary] ?? .forward)
            else { continue }
            cell.configure(with: model)
        }
    }

    // MARK: Geometry

    private struct Anchor {
        let index: Int
        let fraction: CGFloat
    }

    private func rebuildIndex() {
        flat = loaded.flatMap { items(for: $0) }
        flatPositions = Dictionary(
            flat.enumerated().map { ($0.element, $0.offset) },
            uniquingKeysWith: { first, _ in first }
        )

        residentPages = loaded.flatMap { pages[$0] ?? [] }
        residentPositions = Dictionary(
            residentPages.enumerated().map { ($0.element, $0.offset) },
            uniquingKeysWith: { first, _ in first }
        )

        chapterPositions = [:]
        for chapter in loaded {
            for (index, page) in (pages[chapter] ?? []).enumerated() {
                chapterPositions[page] = chapterPositions[page] ?? index
            }
        }

        revision += 1
    }

    private func anchor(at y: CGFloat, in flat: [ReaderItem], width: CGFloat) -> Anchor? {
        guard !flat.isEmpty else { return nil }

        var top: CGFloat = 0
        for (index, item) in flat.enumerated() {
            let extent = extent(of: item, width: width)
            if y < top + extent || index == flat.count - 1 {
                let fraction = extent > 0 ? (y - top) / extent : 0
                return Anchor(index: index, fraction: min(max(0, fraction), 1))
            }
            top += extent
        }
        return Anchor(index: flat.count - 1, fraction: 1)
    }

    private func position(of anchor: Anchor, in flat: [ReaderItem], width: CGFloat) -> CGFloat {
        guard anchor.index < flat.count else { return 0 }

        var top: CGFloat = 0
        for item in flat.prefix(anchor.index) {
            top += extent(of: item, width: width)
        }
        return top + extent(of: flat[anchor.index], width: width) * anchor.fraction
    }

    private func scrollByViewport(forward: Bool) -> Bool {
        let step = collectionView.bounds.height * Nudge.factor
        var offset = collectionView.contentOffset
        offset.y += forward ? step : -step
        offset.y = min(
            max(0, offset.y),
            max(0, collectionView.contentSize.height - collectionView.bounds.height)
        )
        guard abs(offset.y - collectionView.contentOffset.y) > 1 else { return false }
        collectionView.setContentOffset(offset, animated: true)
        return true
    }

    private func share(_ image: UIImage, page: ReaderPage) {
        let caption = shareCaption?(page.chapter)
        let item = PageActivityItem(
            image: image,
            title: caption?.title ?? "",
            subtitle: caption?.subtitle ?? "Page \(page.index + 1)"
        )

        let activity = UIActivityViewController(activityItems: [item], applicationActivities: nil)
        activity.popoverPresentationController?.sourceView = collectionView
        activity.popoverPresentationController?.sourceRect = CGRect(
            origin: CGPoint(x: collectionView.bounds.midX, y: collectionView.bounds.midY),
            size: .zero
        )
        present(activity, animated: true)
    }

    private func save(_ image: UIImage) {
        Task { @MainActor in
            do {
                let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
                guard status == .authorized || status == .limited else { throw SaveError.denied }

                try await PHPhotoLibrary.shared().performChanges {
                    PHAssetChangeRequest.creationRequestForAsset(from: image)
                }
                onSaved?(.success(()))
            } catch SaveError.denied {
                AppLog.shared.log(
                    "page save failed - photo library access denied", level: .warning,
                    category: .reader)
                onSaved?(.failure(SaveError.denied))
            } catch {
                AppLog.shared.log("page save failed - \(error)", category: .reader)
                onSaved?(.failure(error))
            }
        }
    }

    private func captureViewportSnapshot() -> UIImage? {
        let bounds = collectionView.bounds
        guard bounds.width > 0, bounds.height > 0 else { return nil }

        return UIGraphicsImageRenderer(bounds: bounds).image { _ in
            collectionView.drawHierarchy(in: bounds, afterScreenUpdates: false)
        }
    }

    @objc private func handleTap(_ gesture: UITapGestureRecognizer) {
        onSingleTap?(gesture.location(in: nil))
    }

    private func beginMutation() {
        mutations += 1
        guard mutations == 1 else { return }

        flushInvalidation()

        let width = pageWidth
        let axis = configuration.mode.isVertical
            ? collectionView.contentOffset.y
            : collectionView.contentOffset.x
        held = anchor(at: axis, in: flat, width: width).map {
            Hold(
                item: flat[$0.index],
                fraction: $0.fraction,
                position: position(of: $0, in: flat, width: width)
            )
        }
    }

    private func holdSeek(to item: ReaderItem) {
        guard mutations > 0 else { return }
        held = Hold(item: item, fraction: 0, position: 0, displaced: true)
    }

    private func endMutation() {
        guard mutations == 1 else {
            mutations = max(0, mutations - 1)
            return
        }
        settle()
        mutations = 0
        reportVisiblePage()
    }

    private func settle() {
        let hold = held
        held = nil

        let vertical = configuration.mode.isVertical
        let axis = {
            vertical ? self.collectionView.contentOffset.y : self.collectionView.contentOffset.x
        }
        let viewport = vertical ? collectionView.bounds.height : collectionView.bounds.width

        repeat {
            collectionView.layoutIfNeeded()

            let width = pageWidth

            var target: CGFloat?
            if let hold, let index = flatPositions[hold.item] {
                let anchor = Anchor(index: index, fraction: hold.fraction)
                let walked = position(of: anchor, in: flat, width: width)

                let total = flat.reduce(CGFloat.zero) { $0 + extent(of: $1, width: width) }
                let restored = min(max(0, walked), max(0, total - viewport))

                let needed = hold.displaced || abs(walked - hold.position) > 1
                if needed, abs(restored - axis()) > 1 { target = restored }
            }

            guard target != nil || pendingInvalidation else { return }
            pendingInvalidation = false

            let offset = axis()
            let adjustment = target.map { $0 - offset } ?? 0

            let context = FullInvalidationContext()
            context.contentOffsetAdjustment =
                vertical ? CGPoint(x: 0, y: adjustment) : CGPoint(x: adjustment, y: 0)
            collectionView.collectionViewLayout.invalidateLayout(with: context)
            collectionView.layoutIfNeeded()

            if let target, abs(axis() - target) > 1 {
                var point = collectionView.contentOffset
                if vertical { point.y = target } else { point.x = target }
                setOffsetWithoutAnimation(point)
            }
        } while pendingInvalidation
    }

    private func resetPreloadRequests() {
        requestedNext = false
        requestedPrevious = false
    }

    private func makeLayout() -> UICollectionViewCompositionalLayout {
        let mode = configuration.mode
        let padding = configuration.horizontalPadding

        let configuration = UICollectionViewCompositionalLayoutConfiguration()
        configuration.scrollDirection = mode.isVertical ? .vertical : .horizontal

        return UICollectionViewCompositionalLayout(
            sectionProvider: { [weak self] index, environment in
                guard let self, index < self.loaded.count else { return nil }
                let chapter = self.loaded[index]
                let sectionItems = self.items(for: chapter)
                guard !sectionItems.isEmpty else { return nil }

                if mode.isPaged {
                    return Self.pagedSection(count: sectionItems.count, environment: environment)
                }

                return self.continuousSection(
                    items: sectionItems,
                    padding: padding,
                    environment: environment
                )
            },
            configuration: configuration
        )
    }

    private static func pagedSection(
        count: Int,
        environment: NSCollectionLayoutEnvironment
    ) -> NSCollectionLayoutSection {
        let size = NSCollectionLayoutSize(
            widthDimension: .fractionalWidth(1),
            heightDimension: .fractionalHeight(1)
        )
        let item = NSCollectionLayoutItem(layoutSize: size)
        let group = NSCollectionLayoutGroup.horizontal(layoutSize: size, subitems: [item])
        return NSCollectionLayoutSection(group: group)
    }

    private func continuousSection(
        items sectionItems: [ReaderItem],
        padding: CGFloat,
        environment: NSCollectionLayoutEnvironment
    ) -> NSCollectionLayoutSection {
        let containerWidth = environment.container.effectiveContentSize.width
        let width = max(1, containerWidth - padding * 2)
        let heights = sectionItems.map { extent(of: $0, width: width) }
        let total = heights.reduce(0, +)

        let group = NSCollectionLayoutGroup.custom(
            layoutSize: NSCollectionLayoutSize(
                widthDimension: .fractionalWidth(1),
                heightDimension: .absolute(max(1, total))
            )
        ) { _ in
            var y: CGFloat = 0
            return zip(sectionItems, heights).map { item, height in
                let inset: CGFloat = item.page == nil ? 0 : padding
                let frame = CGRect(
                    x: inset,
                    y: y,
                    width: containerWidth - inset * 2,
                    height: height
                )
                y += height
                return NSCollectionLayoutGroupCustomItem(frame: frame)
            }
        }

        return NSCollectionLayoutSection(group: group)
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

        let direction = travelDirection(to: boundary)
        separatorDirections[boundary] = direction

        if let model = separatorModel?(boundary, direction) {
            (cell as? SeparatorCell)?.configure(with: model)
        }
        onSeparatorReached?(boundary, direction)
    }

    func collectionView(
        _ collectionView: UICollectionView,
        didEndDisplaying cell: UICollectionViewCell,
        forItemAt indexPath: IndexPath
    ) {
        guard let cell = cell as? PageCell, let page = cell.page, let shown = cell.disappeared(),
            shown.seconds >= PageLog.abandonFloor,
            shown.outcome != .loaded, shown.outcome != .failed,
            pageLog.record(.abandoned, in: page.chapter)
        else { return }

        AppLog.shared.log(
            "chapter \(page.chapter) page \(page.index + 1) left the screen without loading - on screen \(String(format: "%.1f", shown.seconds))s, last state \(shown.outcome.rawValue)",
            level: .warning, category: .reader)
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        reportVisiblePage()
        checkProximity()
        updatePrefetch()
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        if autoAdvancer != nil {
            resetAutoAdvance()
        } else if autoScroller != nil {
            stopAutoScroll()
            onAutoScrollEnded?()
        }

        onScrollingChanged?(true)
        Signposts.begin(.readerScroll)
    }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        guard !decelerate else { return }
        onScrollingChanged?(false)
        Signposts.end(.readerScroll)
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        onScrollingChanged?(false)
        Signposts.end(.readerScroll)
    }

    func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
        onScrollingChanged?(false)
        settledAdvance = true
        reportVisiblePage()
    }

    // MARK: Private

    private func reportVisiblePage() {
        guard mutations == 0 else { return }
        let settled = settledAdvance
        settledAdvance = false

        guard let page = centremostPage() else { return }
        guard page != lastReportedPage || settled else { return }
        guard let index = chapterPositions[page] else { return }

        lastReportedPage = page
        let origin: Origin =
            settled || collectionView.isDragging || collectionView.isDecelerating
                || autoScroller != nil
            ? .reading : .layout

        onVisiblePageChanged?(page, index, pages[page.chapter]?.count ?? 0, origin)
    }

    private func centremostPage() -> ReaderPage? {
        centremostPath().flatMap { dataSource.itemIdentifier(for: $0)?.page }
    }

    private func centremostPath() -> IndexPath? {
        let bounds = collectionView.bounds
        guard
            let candidates = collectionView.collectionViewLayout
                .layoutAttributesForElements(in: bounds)
        else { return nil }

        let vertical = configuration.mode.isVertical
        let centre = vertical ? bounds.midY : bounds.midX

        var best: (path: IndexPath, distance: CGFloat)?
        for attributes in candidates where attributes.representedElementCategory == .cell {
            let mid = vertical ? attributes.frame.midY : attributes.frame.midX
            let distance = abs(mid - centre)
            if best == nil || distance < best!.distance {
                best = (attributes.indexPath, distance)
            }
        }

        return best?.path
    }

    private func checkProximity() {
        let threshold = configuration.preloadThreshold
        let vertical = configuration.mode.isVertical

        let offset = vertical ? collectionView.contentOffset.y : collectionView.contentOffset.x
        let extent = vertical ? collectionView.bounds.height : collectionView.bounds.width
        let content =
            vertical ? collectionView.contentSize.height : collectionView.contentSize.width

        let fromStart = offset
        let fromEnd = content - (offset + extent)

        if fromEnd < threshold {
            if !requestedNext {
                requestedNext = true
                onNeedsChapter?(.end)
            }
        } else {
            requestedNext = false
        }

        if fromStart < threshold {
            if !requestedPrevious {
                requestedPrevious = true
                onNeedsChapter?(.start)
            }
        } else {
            requestedPrevious = false
        }
    }

    private func updatePrefetch() {
        guard !residentPages.isEmpty else { return }

        var visible = collectionView.indexPathsForVisibleItems
            .compactMap { dataSource.itemIdentifier(for: $0)?.page }
            .compactMap { residentPositions[$0] }

        if visible.isEmpty, let last = lastReportedPage, let index = residentPositions[last] {
            visible = [index]
        }

        guard let lower = visible.min(), let upper = visible.max() else { return }
        prefetcher.update(visible: lower..<(upper + 1), in: residentPages, revision: revision)
    }
}

// MARK: - Invalidation

private final class FullInvalidationContext: UICollectionViewLayoutInvalidationContext {
    override var invalidateEverything: Bool { true }
}

private enum SaveError: DescribableError {
    case denied

    var errorDescription: String? { "Couldn't Save Page" }

    var failureReason: String? {
        "\(Constants.App.name) has no permission to add to your photo library. Allow it in the Settings app, under Apps > \(Constants.App.name) > Photos."
    }

    var isRetryable: Bool { false }
}
