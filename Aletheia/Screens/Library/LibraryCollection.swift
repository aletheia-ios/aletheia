//
//  LibraryCollection.swift
//  Aletheia
//
//  Created by Angelo Carasig on 17/9/2026.
//

import SwiftUI
import Tagged
import UIKit

struct LibraryCollection: UIViewControllerRepresentable {
    let sections: [LibraryViewModel.Section]
    let columns: Int
    let blurred: Set<SeriesRecord.ID>
    let folded: Set<LibraryViewModel.SectionID>
    let zoom: Namespace.ID
    let proxy: Proxy
    let handoff: Handoff?
    var bottomInset: CGFloat = 0
    var selection: Set<SeriesRecord.ID>?
    var activity: (SeriesRecord.ID) -> LibraryCard.Activity?
    var selected: (SeriesRecord.ID) -> Bool?
    var onOpen: (LibraryRoute) -> Void
    var onSelect: (SeriesRecord.ID, Bool) -> Void
    var onAction: (LibrarySeriesAction, SeriesRecord.ID) -> Void
    var onFold: (LibraryViewModel.Section) -> Void
    var onSort: (LibraryViewModel.Section) -> Void
    var onRefreshSection: (LibraryViewModel.Section) -> Void
    var onRandom: (LibraryViewModel.Section) -> Void
    var onCollapseOthers: (LibraryViewModel.Section) -> Void
    var onMarkAllRead: (LibraryViewModel.Section) -> Void
    var onEditSection: (LibraryViewModel.Section) -> Void
    var onDeleteSection: (LibraryViewModel.Section) -> Void
    var onRefresh: () -> Void
    var onUnlock: (LibraryViewModel.Section) -> Void
    var onClearFilters: () -> Void

    @MainActor @Observable
    final class Proxy {
        var activeSection: LibraryViewModel.SectionID?
        @ObservationIgnored weak var controller: LibraryCollectionController?

        func jump(to id: LibraryViewModel.SectionID) { controller?.scroll(to: id) }
        func top() { controller?.scrollToTop() }
    }

    func makeUIViewController(context: Context) -> LibraryCollectionController {
        let controller = LibraryCollectionController(proxy: proxy)
        proxy.controller = controller
        return controller
    }

    func updateUIViewController(_ controller: LibraryCollectionController, context: Context) {
        controller.hooks = Hooks(
            zoom: zoom,
            activity: activity,
            selected: selected,
            onOpen: onOpen,
            onSelect: onSelect,
            onAction: onAction,
            onFold: onFold,
            onSort: onSort,
            onRefreshSection: onRefreshSection,
            onRandom: onRandom,
            onCollapseOthers: onCollapseOthers,
            onMarkAllRead: onMarkAllRead,
            onEditSection: onEditSection,
            onDeleteSection: onDeleteSection,
            onRefresh: onRefresh,
            onUnlock: onUnlock,
            onClearFilters: onClearFilters
        )
        controller.handoff = handoff
        controller.bottomInset = bottomInset
        controller.apply(sections: sections, columns: columns, blurred: blurred, folded: folded)
        controller.select(selection)
    }

    struct Handoff {
        let text: String
        let onSelect: (String) -> Void
    }

    struct Hooks {
        let zoom: Namespace.ID
        let activity: (SeriesRecord.ID) -> LibraryCard.Activity?
        let selected: (SeriesRecord.ID) -> Bool?
        let onOpen: (LibraryRoute) -> Void
        let onSelect: (SeriesRecord.ID, Bool) -> Void
        let onAction: (LibrarySeriesAction, SeriesRecord.ID) -> Void
        let onFold: (LibraryViewModel.Section) -> Void
        let onSort: (LibraryViewModel.Section) -> Void
        let onRefreshSection: (LibraryViewModel.Section) -> Void
        let onRandom: (LibraryViewModel.Section) -> Void
        let onCollapseOthers: (LibraryViewModel.Section) -> Void
        let onMarkAllRead: (LibraryViewModel.Section) -> Void
        let onEditSection: (LibraryViewModel.Section) -> Void
        let onDeleteSection: (LibraryViewModel.Section) -> Void
        let onRefresh: () -> Void
        let onUnlock: (LibraryViewModel.Section) -> Void
        let onClearFilters: () -> Void
    }
}

final class LibraryCollectionController: UIViewController, UICollectionViewDelegate {
    typealias SectionID = LibraryViewModel.SectionID
    typealias DataSource = UICollectionViewDiffableDataSource<SectionID, Item>

    enum Item: Hashable {
        case entry(LibraryRoute)
        case locked(SectionID)
        case empty(SectionID, filteredOut: Bool)
    }

    var hooks: LibraryCollection.Hooks?
    var handoff: LibraryCollection.Handoff? {
        didSet {
            guard handoff?.text != oldValue?.text else { return }
            if (handoff == nil) != (oldValue == nil) {
                layout.configuration = makeConfiguration()
            }
            for view in collectionView.visibleSupplementaryViews(ofKind: Layout.handoffKind) {
                (view as? UICollectionViewCell)?.contentConfiguration = handoffConfiguration()
            }
        }
    }

    var bottomInset: CGFloat = 0 {
        didSet {
            guard bottomInset != oldValue else { return }
            collectionView.contentInset.bottom = bottomInset
            collectionView.verticalScrollIndicatorInsets.bottom = bottomInset
        }
    }

    private enum Layout {
        static let headerKind = UICollectionView.elementKindSectionHeader
        static let handoffKind = "handoff"
        static let estimatedHandoff: CGFloat = 64
        static let estimatedCard: CGFloat = 220
        static let estimatedBlock: CGFloat = 200
        static let estimatedHeader: CGFloat = 44
        static let edgeSlack: CGFloat = 8
        static let glide: TimeInterval = 0.7
    }

    private let proxy: LibraryCollection.Proxy
    private let dimensions = Dimensions()
    private var sections: [LibraryViewModel.Section] = []
    private var bySection: [SectionID: LibraryViewModel.Section] = [:]
    private var entries: [LibraryRoute: LibraryViewModel.Entry] = [:]
    private var blurred: Set<SeriesRecord.ID> = []
    private var folded: Set<SectionID> = []
    private var columns = 1
    private var activeSection: SectionID?
    private var applying = false

    init(proxy: LibraryCollection.Proxy) {
        self.proxy = proxy
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private lazy var collectionView: UICollectionView = {
        let view = UICollectionView(frame: .zero, collectionViewLayout: makeLayout())
        view.backgroundColor = .clear
        view.accessibilityIdentifier = "library.grid"
        view.contentInsetAdjustmentBehavior = .always
        view.topEdgeEffect.style = .soft
        view.bottomEdgeEffect.style = .soft
        view.delegate = self
        view.allowsMultipleSelectionDuringEditing = true
        view.alwaysBounceVertical = true
        view.keyboardDismissMode = .onDrag
        return view
    }()

    private lazy var dataSource: DataSource = {
        let card = UICollectionView.CellRegistration<UICollectionViewCell, Item> {
            [weak self] cell, _, item in
            guard let self, let hooks, case .entry(let route) = item,
                let entry = entries[route]
            else { return }
            cell.accessibilityIdentifier = "library.card"
            cell.contentConfiguration = UIHostingConfiguration {
                LibraryCardCell(
                    entry: entry,
                    obscured: self.blurred.contains(entry.id),
                    zoom: ZoomSource(id: route.zoomID, namespace: hooks.zoom),
                    activity: hooks.activity,
                    selected: hooks.selected
                )
            }
            .margins(.all, 0)
        }

        let block = UICollectionView.CellRegistration<UICollectionViewCell, Item> {
            [weak self] cell, _, item in
            guard let self, let hooks else { return }
            cell.contentConfiguration = UIHostingConfiguration {
                switch item {
                case .locked(let id):
                    if let section = self.bySection[id] {
                        LibraryLockedSection(section: section) { hooks.onUnlock(section) }
                    }
                case .empty(_, let filteredOut):
                    LibraryEmptySection(
                        filteredOut: filteredOut, onClearFilters: hooks.onClearFilters)
                case .entry:
                    EmptyView()
                }
            }
            .margins(.all, 0)
        }

        let header = UICollectionView.SupplementaryRegistration<UICollectionViewCell>(
            elementKind: Layout.headerKind
        ) { [weak self] view, _, indexPath in
            view.contentConfiguration = self?.headerConfiguration(at: indexPath.section)
        }

        let handoff = UICollectionView.SupplementaryRegistration<UICollectionViewCell>(
            elementKind: Layout.handoffKind
        ) { [weak self] view, _, _ in
            view.contentConfiguration = self?.handoffConfiguration()
        }

        let source = DataSource(collectionView: collectionView) { view, indexPath, item in
            switch item {
            case .entry:
                view.dequeueConfiguredReusableCell(using: card, for: indexPath, item: item)
            case .locked, .empty:
                view.dequeueConfiguredReusableCell(using: block, for: indexPath, item: item)
            }
        }
        source.supplementaryViewProvider = { view, kind, indexPath in
            kind == Layout.handoffKind
                ? view.dequeueConfiguredReusableSupplementary(using: handoff, for: indexPath)
                : view.dequeueConfiguredReusableSupplementary(using: header, for: indexPath)
        }
        return source
    }()

    private func headerConfiguration(at index: Int) -> (any UIContentConfiguration)? {
        guard let hooks, index < sections.count else { return nil }
        let section = sections[index]
        return UIHostingConfiguration {
            LibrarySectionHeader(
                section: section,
                folded: folded.contains(section.id),
                onFold: { hooks.onFold(section) },
                onSort: { hooks.onSort(section) },
                onRefresh: { hooks.onRefreshSection(section) },
                onRandom: { hooks.onRandom(section) },
                onCollapseOthers: { hooks.onCollapseOthers(section) },
                onMarkAllRead: { hooks.onMarkAllRead(section) },
                onEdit: { hooks.onEditSection(section) },
                onDelete: { hooks.onDeleteSection(section) }
            )
        }
        .margins(.all, 0)
    }

    private func reconfigureHeaders() {
        for path in collectionView.indexPathsForVisibleSupplementaryElements(
            ofKind: Layout.headerKind)
        {
            let view = collectionView.supplementaryView(forElementKind: Layout.headerKind, at: path)
            (view as? UICollectionViewCell)?.contentConfiguration = headerConfiguration(
                at: path.section)
        }
    }

    private func handoffConfiguration() -> (any UIContentConfiguration)? {
        guard let handoff else { return nil }
        return UIHostingConfiguration {
            SearchHandoff(
                text: handoff.text,
                tint: .brand,
                label: { "Search every source for \"\($0)\"" },
                onSelect: handoff.onSelect
            )
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.bottom, dimensions.spacing.space8)
        }
        .margins(.all, 0)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        collectionView.frame = view.bounds
        collectionView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        collectionView.showsVerticalScrollIndicator = false
        view.addSubview(collectionView)

        let refresh = UIRefreshControl()
        refresh.addTarget(self, action: #selector(pulled(_:)), for: .valueChanged)
        collectionView.refreshControl = refresh
    }

    override func didMove(toParent parent: UIViewController?) {
        super.didMove(toParent: parent)
        var host: UIViewController? = self
        while let current = host, !(current.parent is UINavigationController) {
            host = current.parent
        }
        host?.setContentScrollView(collectionView, for: .top)
    }

    @objc private func pulled(_ control: UIRefreshControl) {
        control.endRefreshing()
        hooks?.onRefresh()
    }

    func apply(
        sections: [LibraryViewModel.Section], columns: Int, blurred: Set<SeriesRecord.ID>,
        folded: Set<SectionID>
    ) {
        let columns = max(1, columns)
        let foldOnly =
            sections == self.sections && columns == self.columns && blurred == self.blurred
        guard !foldOnly || folded != self.folded else { return }

        applying = true
        let anchor = foldOnly ? nil : anchorBeforeUpdate()

        let columnsChanged = columns != self.columns
        let changedBlur = blurred.symmetricDifference(self.blurred)
        self.sections = sections
        self.columns = columns
        self.blurred = blurred
        self.folded = folded
        bySection = Dictionary(
            sections.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

        var snapshot = NSDiffableDataSourceSnapshot<SectionID, Item>()
        var next: [LibraryRoute: LibraryViewModel.Entry] = [:]
        for section in sections {
            snapshot.appendSections([section.id])
            if folded.contains(section.id) {
                continue
            } else if section.isLocked {
                snapshot.appendItems([.locked(section.id)], toSection: section.id)
            } else if section.entries.isEmpty {
                snapshot.appendItems(
                    [.empty(section.id, filteredOut: section.isFilteredOut)], toSection: section.id)
            } else {
                let routes = section.entries.map { entry in
                    let route = LibraryRoute(section: section.id, series: entry.id)
                    next[route] = entry
                    return route
                }
                snapshot.appendItems(routes.map(Item.entry), toSection: section.id)
            }
        }

        let changed = collectionView.indexPathsForVisibleItems.compactMap { path -> Item? in
            guard let item = dataSource.itemIdentifier(for: path) else { return nil }
            if case .entry(let route) = item,
                next[route] != entries[route] || changedBlur.contains(route.series)
            {
                return item
            }
            return nil
        }
        entries = next
        snapshot.reconfigureItems(changed.filter { snapshot.indexOfItem($0) != nil })

        dataSource.apply(snapshot, animatingDifferences: foldOnly)
        if columnsChanged { collectionView.collectionViewLayout.invalidateLayout() }
        reconfigureHeaders()
        restore(anchor)
        applying = false

        Task { @MainActor [weak self] in self?.reportActiveSection() }
    }

    private struct Anchor {
        let section: SectionID
        let offsetInSection: CGFloat
    }

    private func anchorBeforeUpdate() -> Anchor? {
        guard !collectionView.isTracking, !collectionView.isDragging,
            !collectionView.isDecelerating, collectionView.refreshControl?.isRefreshing != true,
            collectionView.contentOffset.y == clamped(collectionView.contentOffset.y)
        else { return nil }
        guard let section = activeSection, let top = headerTop(of: section) else { return nil }
        return Anchor(section: section, offsetInSection: edge - top)
    }

    private func restore(_ anchor: Anchor?) {
        guard let anchor else { return }
        collectionView.layoutIfNeeded()
        guard let top = headerTop(of: anchor.section) else { return }
        let target = top + anchor.offsetInSection - collectionView.adjustedContentInset.top
        if abs(target - collectionView.contentOffset.y) > 0.5 {
            collectionView.contentOffset.y = clamped(target)
        }
    }

    private var edge: CGFloat {
        collectionView.contentOffset.y + collectionView.adjustedContentInset.top
    }

    private func headerTop(of section: SectionID) -> CGFloat? {
        guard let index = sections.firstIndex(where: { $0.id == section }),
            index < collectionView.numberOfSections
        else { return nil }
        return collectionView.layoutAttributesForSupplementaryElement(
            ofKind: Layout.headerKind, at: IndexPath(item: 0, section: index)
        )?.frame.minY
    }

    private func clamped(_ y: CGFloat) -> CGFloat {
        let insets = collectionView.adjustedContentInset
        let lowest = -insets.top
        let highest = max(
            lowest, collectionView.contentSize.height - collectionView.bounds.height + insets.bottom
        )
        return min(max(y, lowest), highest)
    }

    func scroll(to section: SectionID) {
        guard let top = headerTop(of: section) else { return }
        glide(to: clamped(top - collectionView.adjustedContentInset.top))
    }

    func scrollToTop() {
        glide(to: -collectionView.adjustedContentInset.top)
    }

    private func glide(to y: CGFloat) {
        glideLink?.isEnabled = false
        glide = Glide(from: collectionView.contentOffset.y, to: y, start: 0)
        let link = UIUpdateLink(view: collectionView, actionTarget: self, selector: #selector(step))
        link.requiresContinuousUpdates = true
        link.isEnabled = true
        glideLink = link
    }

    private struct Glide {
        let from: CGFloat
        let to: CGFloat
        var start: TimeInterval
    }

    private var glide: Glide?
    private var glideLink: UIUpdateLink?

    @objc private func step(_ link: UIUpdateLink, _ info: UIUpdateInfo) {
        guard var glide else { return endGlide() }
        if glide.start == 0 {
            glide.start = info.modelTime
            self.glide = glide
        }
        let t = min(1, (info.modelTime - glide.start) / Layout.glide)
        let eased = 1 - pow(1 - t, 5)
        collectionView.contentOffset.y = glide.from + (glide.to - glide.from) * eased
        if t >= 1 { endGlide() }
    }

    private func endGlide() {
        glideLink?.isEnabled = false
        glideLink = nil
        glide = nil
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        endGlide()
        Signposts.begin(.libraryScroll)
    }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if !decelerate { Signposts.end(.libraryScroll) }
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        Signposts.end(.libraryScroll)
    }

    private func reportActiveSection() {
        guard !applying else { return }
        let edge = edge + Layout.edgeSlack
        var found: SectionID?
        for section in sections {
            guard let top = headerTop(of: section.id), top <= edge else { break }
            found = section.id
        }
        if found != activeSection {
            activeSection = found
            proxy.activeSection = found
        }
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        reportActiveSection()
    }

    func select(_ selection: Set<SeriesRecord.ID>?) {
        if collectionView.isEditing != (selection != nil) {
            collectionView.isEditing = selection != nil
        }
        let wanted = selection ?? []
        let current = Set(collectionView.indexPathsForSelectedItems ?? [])
        for item in dataSource.snapshot().itemIdentifiers {
            guard case .entry(let route) = item, let path = dataSource.indexPath(for: item) else {
                continue
            }
            let picked = wanted.contains(route.series)
            guard picked != current.contains(path) else { continue }
            if picked {
                collectionView.selectItem(at: path, animated: false, scrollPosition: [])
            } else {
                collectionView.deselectItem(at: path, animated: false)
            }
        }
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard case .entry(let route) = dataSource.itemIdentifier(for: indexPath) else {
            collectionView.deselectItem(at: indexPath, animated: false)
            return
        }
        if collectionView.isEditing {
            hooks?.onSelect(route.series, true)
        } else {
            collectionView.deselectItem(at: indexPath, animated: false)
            hooks?.onOpen(route)
        }
    }

    func collectionView(_ collectionView: UICollectionView, didDeselectItemAt indexPath: IndexPath)
    {
        guard collectionView.isEditing,
            case .entry(let route) = dataSource.itemIdentifier(for: indexPath)
        else { return }
        hooks?.onSelect(route.series, false)
    }

    func collectionView(
        _ collectionView: UICollectionView,
        shouldBeginMultipleSelectionInteractionAt indexPath: IndexPath
    ) -> Bool {
        collectionView.isEditing
    }

    func collectionView(
        _ collectionView: UICollectionView,
        contextMenuConfigurationForItemsAt indexPaths: [IndexPath],
        point: CGPoint
    ) -> UIContextMenuConfiguration? {
        guard !collectionView.isEditing, indexPaths.count == 1, let path = indexPaths.first,
            case .entry(let route) = dataSource.itemIdentifier(for: path)
        else { return nil }

        return UIContextMenuConfiguration(actionProvider: { [weak self] _ in
            func item(_ action: LibrarySeriesAction) -> UIAction {
                UIAction(
                    title: action.title, image: UIImage(systemName: action.systemImage),
                    attributes: action.isDestructive ? .destructive : []
                ) { _ in self?.hooks?.onAction(action, route.series) }
            }
            return UIMenu(children: [
                UIMenu(options: .displayInline, children: [item(.markRead), item(.markUnread)]),
                UIMenu(options: .displayInline, children: [item(.refresh), item(.refreshDetails)]),
                UIMenu(
                    options: .displayInline,
                    children: [item(.addToCollection), item(.removeFromCollection)]),
                UIMenu(options: .displayInline, children: [item(.removeFromLibrary)]),
            ])
        })
    }

    private var layout: UICollectionViewCompositionalLayout {
        collectionView.collectionViewLayout as! UICollectionViewCompositionalLayout
    }

    private func makeLayout() -> UICollectionViewCompositionalLayout {
        UICollectionViewCompositionalLayout(
            sectionProvider: { [weak self] index, _ in
                guard let self, index < sections.count else { return nil }
                return layout(for: sections[index])
            },
            configuration: makeConfiguration())
    }

    private func makeConfiguration() -> UICollectionViewCompositionalLayoutConfiguration {
        let configuration = UICollectionViewCompositionalLayoutConfiguration()
        configuration.interSectionSpacing = dimensions.spacing.space16
        if handoff != nil {
            configuration.boundarySupplementaryItems = [
                NSCollectionLayoutBoundarySupplementaryItem(
                    layoutSize: NSCollectionLayoutSize(
                        widthDimension: .fractionalWidth(1),
                        heightDimension: .estimated(Layout.estimatedHandoff)),
                    elementKind: Layout.handoffKind,
                    alignment: .top)
            ]
        }
        return configuration
    }

    private func layout(for section: LibraryViewModel.Section) -> NSCollectionLayoutSection {
        let margin = dimensions.screenMargin
        let group: NSCollectionLayoutGroup

        if section.isLocked || section.entries.isEmpty {
            let size = NSCollectionLayoutSize(
                widthDimension: .fractionalWidth(1),
                heightDimension: .estimated(Layout.estimatedBlock))
            group = .horizontal(
                layoutSize: size, subitems: [NSCollectionLayoutItem(layoutSize: size)])
        } else {
            let item = NSCollectionLayoutItem(
                layoutSize: NSCollectionLayoutSize(
                    widthDimension: .fractionalWidth(1 / CGFloat(columns)),
                    heightDimension: .estimated(Layout.estimatedCard)))
            group = .horizontal(
                layoutSize: NSCollectionLayoutSize(
                    widthDimension: .fractionalWidth(1),
                    heightDimension: .estimated(Layout.estimatedCard)),
                repeatingSubitem: item, count: columns)
            group.interItemSpacing = .fixed(dimensions.spacing.space12)
        }

        let result = NSCollectionLayoutSection(group: group)
        result.interGroupSpacing = dimensions.spacing.space16
        result.contentInsets = NSDirectionalEdgeInsets(
            top: 0, leading: margin, bottom: 0, trailing: margin)
        result.boundarySupplementaryItems = [
            NSCollectionLayoutBoundarySupplementaryItem(
                layoutSize: NSCollectionLayoutSize(
                    widthDimension: .fractionalWidth(1),
                    heightDimension: .estimated(Layout.estimatedHeader)),
                elementKind: Layout.headerKind,
                alignment: .top)
        ]
        return result
    }
}

private struct LibraryCardCell: View {
    let entry: LibraryViewModel.Entry
    let obscured: Bool
    let zoom: ZoomSource
    let activity: (SeriesRecord.ID) -> LibraryCard.Activity?
    let selected: (SeriesRecord.ID) -> Bool?

    var body: some View {
        LibraryCard(
            title: entry.title,
            cover: entry.cover,
            sourceID: entry.sourceId,
            unreadCount: entry.unreadCount,
            activity: activity(entry.id),
            selected: selected(entry.id),
            obscured: obscured,
            zoom: zoom
        )
    }
}

struct LibraryLockedSection: View {
    let section: LibraryViewModel.Section
    var onUnlock: () -> Void

    var body: some View {
        UnavailableView("Locked", systemImage: "faceid") {
            if !section.isFiltered {
                Text("^[\(section.total) series](inflect: true) behind Face ID.")
            } else if section.entries.isEmpty {
                Text(
                    "None of the ^[\(section.total) series](inflect: true) behind Face ID match your filters."
                )
            } else {
                Text(
                    "\(section.entries.count) of ^[\(section.total) series](inflect: true) behind Face ID."
                )
            }
        } actions: {
            Button("Unlock", action: onUnlock)
                .buttonStyle(.glassProminent)
        }
    }
}

struct LibraryEmptySection: View {
    let filteredOut: Bool
    var onClearFilters: () -> Void

    var body: some View {
        if filteredOut {
            UnavailableView("No Matching Series", systemImage: "line.3.horizontal.decrease") {
                Text("None of these series match your filters.")
            } actions: {
                Button("Clear Filters", action: onClearFilters)
            }
        } else {
            UnavailableView("No Series", systemImage: "books.vertical") {
                Text("Open a series and add it to this collection from its page.")
            }
        }
    }
}
