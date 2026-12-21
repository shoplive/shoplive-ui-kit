import UIKit
import ShoplivePlayerSDK

/// A scrolling list of campaign cards: grid, single column list or horizontal carousel.
///
/// Campaigns come from `ShoplivePlayerAPI.getCampaigns`, page by page. The next page is
/// requested before the user reaches the end. Use `Options.upcoming()` for a list of scheduled
/// broadcasts. The host app must call `Shoplive.initialize(...)` first.
@MainActor
public final class ShopliveCampaignListView: UIView {

    public enum Layout {
        /// `columns: 1` is a single column list.
        case grid(columns: Int)
        /// Horizontal row of cards with a fixed card width.
        case carousel(itemWidth: CGFloat)
        /// Your own `UICollectionViewLayout`, for example a `UICollectionViewCompositionalLayout`.
        /// The closure runs each time the layout is applied. The layout decides the card sizes.
        /// Use `ShopliveCampaignCardView.height(forWidth:style:)` to size a card from its width.
        case custom(() -> UICollectionViewLayout)
    }

    public struct Options {
        public var layout: Layout = .grid(columns: 2)
        public var spacing: CGFloat = 12
        public var contentInsets = UIEdgeInsets(top: 12, left: 16, bottom: 12, right: 16)
        public var backgroundColor: UIColor = .systemBackground
        public var showsScrollIndicator = false
        /// Pull to refresh. Ignored in the carousel layout.
        public var isRefreshEnabled = true

        // Data source
        public var pageSize = 20
        public var statuses: [ShopliveCampaignListRequest.Status] = [.onAir, .closed]
        public var order: ShopliveCampaignListRequest.Order = .descending
        /// Request the next page when this many items remain.
        public var prefetchThreshold = 4

        public var card = ShopliveCampaignCardView.Style()

        // Impression log
        /// A card counts as an impression when this share of it is visible (0 to 1).
        public var impressionVisibleRatio: CGFloat = 0.5
        /// ...and stays visible this long (seconds). 0 means at once.
        public var impressionDwell: TimeInterval = 0

        public init() {}

        /// Scheduled broadcasts: not started yet, soonest first, with the schedule and an action button.
        public static func upcoming(actionTitle: String? = "알림 받기") -> Options {
            var o = Options()
            o.layout = .grid(columns: 1)
            o.statuses = [.ready]
            o.order = .ascending
            o.card.showsSchedule = true
            o.card.showsMetrics = false
            o.card.actionTitle = actionTitle
            return o
        }
    }

    public var options: Options { didSet { applyOptions() } }
    /// The collection view. Use it for anything the options do not cover, for example
    /// `internalCollectionView.contentInset`, `dragDelegate` or `prefetchDataSource`.
    public var collectionView: UICollectionView { internalCollectionView }
    /// Called for every card before it is shown. Change the card here, for example to add a badge.
    public var cardConfigurator: ((_ card: ShopliveCampaignCardView, _ item: ShopliveCampaignListItem, _ indexPath: IndexPath) -> Void)?
    /// Called when a card is tapped. Use it for click logs.
    public var onSelect: ((ShopliveCampaignListItem) -> Void)?
    /// Called when a card is shown to the user, once for each item after each `reload()`.
    /// Set `Options.impressionVisibleRatio` and `Options.impressionDwell` to define "shown". Use it for impression logs.
    public var onImpression: ((_ item: ShopliveCampaignListItem, _ index: Int) -> Void)?
    /// Called when the card action button is tapped.
    public var onActionTapped: ((ShopliveCampaignListItem) -> Void)?
    public var onLoadError: ((Error) -> Void)?
    /// Called after each page is loaded.
    public var onLoaded: ((_ items: [ShopliveCampaignListItem], _ hasMore: Bool) -> Void)?

    public private(set) var items: [ShopliveCampaignListItem] = []

    private var nextPage = ShopliveCampaignListRequest.minPage
    private var hasMore = true
    private var isLoading = false
    private var generation = 0
    private var impressed = Set<String>()
    private var pendingImpressions: [String: DispatchWorkItem] = [:]
    private let layout = UICollectionViewFlowLayout()
    private lazy var internalCollectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
    private let refreshControl = UIRefreshControl()

    public init(options: Options = Options()) {
        self.options = options
        super.init(frame: .zero)
        internalCollectionView.dataSource = self
        internalCollectionView.delegate = self
        internalCollectionView.register(CardCell.self, forCellWithReuseIdentifier: CardCell.reuseId)
        internalCollectionView.frame = bounds
        internalCollectionView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        refreshControl.addTarget(self, action: #selector(pulled), for: .valueChanged)
        addSubview(internalCollectionView)
        applyOptions()
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private var isCarousel: Bool {
        if case .carousel = options.layout { return true }
        return false
    }

    private var isCustom: Bool {
        if case .custom = options.layout { return true }
        return false
    }

    private func applyOptions() {
        if case .custom(let make) = options.layout {
            internalCollectionView.setCollectionViewLayout(make(), animated: false)
        } else {
            if internalCollectionView.collectionViewLayout !== layout {
                internalCollectionView.setCollectionViewLayout(layout, animated: false)
            }
            layout.scrollDirection = isCarousel ? .horizontal : .vertical
            layout.minimumLineSpacing = options.spacing
            layout.minimumInteritemSpacing = options.spacing
            layout.sectionInset = options.contentInsets
        }
        backgroundColor = options.backgroundColor
        internalCollectionView.backgroundColor = options.backgroundColor
        internalCollectionView.showsVerticalScrollIndicator = options.showsScrollIndicator
        internalCollectionView.showsHorizontalScrollIndicator = options.showsScrollIndicator
        internalCollectionView.alwaysBounceVertical = !isCarousel && !isCustom
        internalCollectionView.refreshControl = (options.isRefreshEnabled && !isCarousel && !isCustom) ? refreshControl : nil
        layout.invalidateLayout()
        internalCollectionView.reloadData()
    }

    // MARK: Loading

    /// Clears the list and loads the first page.
    public func reload() {
        generation += 1
        pendingImpressions.values.forEach { $0.cancel() }
        pendingImpressions = [:]
        impressed = []
        items = []
        nextPage = ShopliveCampaignListRequest.minPage
        hasMore = true
        isLoading = false
        internalCollectionView.reloadData()
        loadNextPage()
    }

    @objc private func pulled() { reload() }

    private func loadNextPage() {
        guard !isLoading, hasMore else { return }
        isLoading = true
        let token = generation
        let request = ShopliveCampaignListRequest(
            page: nextPage, size: options.pageSize, statuses: options.statuses, order: options.order)
        Task { [weak self] in
            do {
                let response = try await ShoplivePlayerAPI.getCampaigns(request)
                self?.didLoad(response, token: token)
            } catch {
                self?.didFail(error, token: token)
            }
        }
    }

    private func didLoad(_ response: ShopliveCampaignListResponse, token: Int) {
        guard token == generation else { return }
        isLoading = false
        refreshControl.endRefreshing()
        hasMore = response.hasMore
        if hasMore { nextPage += 1 }
        let start = items.count
        items.append(contentsOf: response.campaigns)
        if start == 0 {
            internalCollectionView.reloadData()
        } else if !response.campaigns.isEmpty {
            internalCollectionView.insertItems(at: (start..<items.count).map { IndexPath(item: $0, section: 0) })
        }
        onLoaded?(response.campaigns, hasMore)
        DispatchQueue.main.async { [weak self] in self?.checkImpressions() }
    }

    /// Finds the cards that are shown enough, and reports each one once.
    private func checkImpressions() {
        guard onImpression != nil else { return }
        let visibleRect = internalCollectionView.bounds
        var visibleKeys = Set<String>()
        for cell in internalCollectionView.visibleCells {
            guard let path = internalCollectionView.indexPath(for: cell), items.indices.contains(path.item) else { continue }
            let area = cell.frame.width * cell.frame.height
            let overlap = cell.frame.intersection(visibleRect)
            guard area > 0, !overlap.isNull, overlap.width * overlap.height / area >= options.impressionVisibleRatio else { continue }
            let item = items[path.item]
            let key = item.campaignKey
            visibleKeys.insert(key)
            if impressed.contains(key) || pendingImpressions[key] != nil { continue }
            if options.impressionDwell <= 0 {
                impressed.insert(key)
                onImpression?(item, path.item)
            } else {
                let work = DispatchWorkItem { [weak self] in
                    guard let self else { return }
                    self.pendingImpressions[key] = nil
                    self.impressed.insert(key)
                    self.onImpression?(item, path.item)
                }
                pendingImpressions[key] = work
                DispatchQueue.main.asyncAfter(deadline: .now() + options.impressionDwell, execute: work)
            }
        }
        // A card that left the screen before the dwell time is not an impression.
        for (key, work) in pendingImpressions where !visibleKeys.contains(key) {
            work.cancel()
            pendingImpressions[key] = nil
        }
    }

    public func scrollViewDidScroll(_ scrollView: UIScrollView) { checkImpressions() }

    private func didFail(_ error: Error, token: Int) {
        guard token == generation else { return }
        isLoading = false
        refreshControl.endRefreshing()
        onLoadError?(error)
    }
}

// MARK: - Data source / layout

extension ShopliveCampaignListView: UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    public func collectionView(_ cv: UICollectionView, numberOfItemsInSection section: Int) -> Int { items.count }

    public func collectionView(_ cv: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = cv.dequeueReusableCell(withReuseIdentifier: CardCell.reuseId, for: indexPath) as! CardCell
        cell.card.style = options.card
        cell.card.configure(with: items[indexPath.item])
        cell.card.onActionTapped = { [weak self] item in self?.onActionTapped?(item) }
        cardConfigurator?(cell.card, items[indexPath.item], indexPath)
        if indexPath.item >= items.count - 1 - options.prefetchThreshold { loadNextPage() }
        return cell
    }

    public func collectionView(_ cv: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        onSelect?(items[indexPath.item])
    }

    public func collectionView(_ cv: UICollectionView, layout l: UICollectionViewLayout,
                               sizeForItemAt indexPath: IndexPath) -> CGSize {
        let insets = options.contentInsets
        switch options.layout {
        case .grid(let columns):
            let n = CGFloat(max(columns, 1))
            let width = floor((cv.bounds.width - insets.left - insets.right - options.spacing * (n - 1)) / n)
            return CGSize(width: max(width, 1), height: ShopliveCampaignCardView.height(forWidth: width, style: options.card))
        case .carousel(let itemWidth):
            return CGSize(width: itemWidth, height: ShopliveCampaignCardView.height(forWidth: itemWidth, style: options.card))
        case .custom:
            return layout.itemSize // not used: a custom layout decides the sizes
        }
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        checkImpressions()
        if !isCustom { layout.invalidateLayout() }
    }
}

private final class CardCell: UICollectionViewCell {
    static let reuseId = "ShopliveCampaignListView.CardCell"
    let card = ShopliveCampaignCardView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        card.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(card)
        NSLayoutConstraint.activate([
            card.topAnchor.constraint(equalTo: contentView.topAnchor),
            card.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            card.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            card.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func prepareForReuse() {
        super.prepareForReuse()
        card.prepareForReuse()
    }
}
