import UIKit
import ShoplivePlayerSDK

/// Scroll direction of `ShopliveFeedView`.
public enum ShopliveFeedDirection {
    case vertical
    case horizontal
}

/// A paging feed of Shoplive campaigns. Each page hosts one `ShoplivePlayerView`.
///
/// - Scroll direction is set with `Options.direction` (vertical or horizontal).
/// - Only the visible page plays; the other pages stop.
/// - Campaigns come from `ShoplivePlayerAPI.getCampaigns`, page by page, or from your own
///   `Options.campaignKeys`. The next page is requested before the user reaches the end.
/// - `Options.isInfinite` decides what happens at the end: start over, or stop and call
///   `onReachedEnd`.
///
/// The host app must call `Shoplive.initialize(...)` before the feed loads.
@MainActor
public final class ShopliveFeedView: UIView {

    /// One page of the feed.
    public struct Page {
        public let campaignKey: String
        /// The list item from the server. `nil` when the page came from `Options.campaignKeys`.
        public let campaign: ShopliveCampaignListItem?
    }

    public struct Options {
        // Layout
        public var direction: ShopliveFeedDirection = .vertical
        public var isScrollEnabled: Bool = true
        public var bounces: Bool = true
        public var showsScrollIndicator: Bool = false
        public var backgroundColor: UIColor = .black

        // Data source
        /// Own campaign keys. When set, the server list is not requested.
        public var campaignKeys: [String]? = nil
        /// Campaigns per request (server list only).
        public var pageSize: Int = 10
        public var statuses: [ShopliveCampaignListRequest.Status] = [.onAir, .closed]
        public var order: ShopliveCampaignListRequest.Order = .descending

        // Loading
        /// Request the next page when this many pages remain. Use 0 to request only at the last page.
        public var prefetchThreshold: Int = 3
        /// `true`: start again from the first page at the end. `false`: stop and call `onReachedEnd`.
        public var isInfinite: Bool = true

        // Playback
        /// Start playing when a page becomes visible.
        public var autoPlay: Bool = true
        public var muteOnStart: Bool = true
        /// Player configuration applied to every page.
        public var player: ShoplivePlayerConfiguration = .default

        public init() {}
    }

    // MARK: Public

    public var options: Options { didSet { applyOptions() } }

    /// Called when the visible page changes.
    public var onPageChanged: ((_ index: Int, _ page: Page) -> Void)?
    /// Player events of every page.
    public var onPlayerEvent: ((_ campaignKey: String, _ event: ShoplivePlayerEvent) -> Void)?
    /// Player requests (navigation, coupon, custom action). The app must handle them.
    public var onPlayerRequest: ((_ campaignKey: String, _ request: ShoplivePlayerRequest) -> Void)?
    /// Called when loading a page fails.
    public var onLoadError: ((Error) -> Void)?
    /// Called once the last page is loaded and `isInfinite` is `false`.
    public var onReachedEnd: (() -> Void)?

    public private(set) var currentIndex: Int = 0
    public private(set) var pages: [Page] = []
    public var isMuted: Bool {
        didSet { visiblePlayer()?.isMuted = isMuted }
    }

    // MARK: Private

    private var nextPage = ShopliveCampaignListRequest.minPage
    private var exhausted = false
    private var isLoading = false
    private var reachedEndSent = false
    /// An infinite feed rotates the loaded pages. A short list is repeated up to this many views,
    /// so the next view is always ready before the user swipes.
    private static let minCycle = 4
    /// The rotation is laid out this many times. The feed jumps back to the middle when the user nears an edge.
    private static let loopBlocks = 100

    /// True when every page is loaded and the feed rotates them.
    private var looping: Bool { options.isInfinite && exhausted && !pages.isEmpty }
    private var displayCount: Int { looping ? cycleLength * Self.loopBlocks : pages.count }
    /// Views in one rotation: the page count, repeated until it is at least `minCycle`.
    private var cycleLength: Int {
        let n = pages.count
        return n * ((Self.minCycle + n - 1) / n)
    }
    private var loopCenter: Int { cycleLength * Self.loopBlocks / 2 }
    private func page(at index: Int) -> Page { pages[index % pages.count] }
    private var generation = 0
    private let layout = UICollectionViewFlowLayout()
    private lazy var collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)

    public init(options: Options = Options()) {
        self.options = options
        self.isMuted = options.muteOnStart
        super.init(frame: .zero)
        setUp()
        applyOptions()
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private func setUp() {
        layout.minimumLineSpacing = 0
        layout.minimumInteritemSpacing = 0
        collectionView.isPagingEnabled = true
        collectionView.contentInsetAdjustmentBehavior = .never
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(PageCell.self, forCellWithReuseIdentifier: PageCell.reuseId)
        collectionView.frame = bounds
        collectionView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(collectionView)
    }

    private func applyOptions() {
        let horizontal = options.direction == .horizontal
        if layout.scrollDirection != (horizontal ? .horizontal : .vertical) {
            layout.scrollDirection = horizontal ? .horizontal : .vertical
            layout.invalidateLayout()
            scroll(toVirtual: currentIndex, animated: false)
        }
        backgroundColor = options.backgroundColor
        collectionView.backgroundColor = options.backgroundColor
        collectionView.isScrollEnabled = options.isScrollEnabled
        collectionView.bounces = options.bounces
        collectionView.showsVerticalScrollIndicator = options.showsScrollIndicator && !horizontal
        collectionView.showsHorizontalScrollIndicator = options.showsScrollIndicator && horizontal
        collectionView.alwaysBounceVertical = options.bounces && !horizontal
        collectionView.alwaysBounceHorizontal = options.bounces && horizontal
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        if layout.itemSize != bounds.size, bounds.size != .zero {
            layout.itemSize = bounds.size
            layout.invalidateLayout()
            scroll(toVirtual: currentIndex, animated: false)
        }
    }

    // MARK: Loading

    /// Clears the feed and loads the first page.
    public func reload() {
        generation += 1
        pages = []
        nextPage = ShopliveCampaignListRequest.minPage
        exhausted = false
        isLoading = false
        reachedEndSent = false
        currentIndex = 0
        collectionView.reloadData()
        collectionView.setContentOffset(.zero, animated: false)
        loadNextPage()
    }

    private func loadNextPage() {
        guard !isLoading, !exhausted else { return }
        if let keys = options.campaignKeys {
            // Keys are a fixed list: load them once, then the feed is complete.
            append(keys.map { Page(campaignKey: $0, campaign: nil) }, exhausted: true)
            return
        }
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
        let atEnd = !response.hasMore
        if !atEnd { nextPage += 1 }
        append(response.campaigns.map { Page(campaignKey: $0.campaignKey, campaign: $0) }, exhausted: atEnd)
    }

    /// Calls `onReachedEnd` once, when the user is on the last page of a finite feed.
    private func notifyEndIfNeeded() {
        guard exhausted, !options.isInfinite, !reachedEndSent,
              pages.isEmpty || currentIndex == pages.count - 1 else { return }
        reachedEndSent = true
        onReachedEnd?()
    }

    private func didFail(_ error: Error, token: Int) {
        guard token == generation else { return }
        isLoading = false
        onLoadError?(error)
    }

    /// Adds pages. `exhausted` is set first, so the last response never triggers another request.
    private func append(_ newPages: [Page], exhausted isLast: Bool) {
        let before = displayCount
        pages.append(contentsOf: newPages)
        exhausted = isLast
        let after = displayCount
        if before == 0 && after > 0 {
            collectionView.reloadData()
            collectionView.setContentOffset(.zero, animated: false)
            collectionView.layoutIfNeeded()
            activate(index: 0)
        } else if looping && before < after && before == pages.count - newPages.count {
            // The feed starts to rotate. Rebuild the list once, then move to the middle.
            collectionView.reloadData()
            collectionView.layoutIfNeeded()
            recenterIfNeeded()
        } else if after > before {
            collectionView.insertItems(at: (before..<after).map { IndexPath(item: $0, section: 0) })
        }
        notifyEndIfNeeded()
    }

    private func loadMoreIfNeeded() {
        guard !exhausted, currentIndex >= pages.count - 1 - options.prefetchThreshold else { return }
        loadNextPage()
    }

    // MARK: Paging

    /// Scrolls to a page.
    public func scrollTo(index: Int, animated: Bool) {
        guard index >= 0, index < pages.count else { return }
        // In a rotating feed, go to the nearest view of that page in the current rotation.
        let target = looping ? currentIndex - currentIndex % cycleLength + index : index
        scroll(toVirtual: target, animated: animated)
    }

    private func scroll(toVirtual index: Int, animated: Bool) {
        guard index >= 0, index < displayCount else { return }
        let position: UICollectionView.ScrollPosition = options.direction == .horizontal ? .left : .top
        collectionView.scrollToItem(at: IndexPath(item: index, section: 0), at: position, animated: animated)
        if !animated { activate(index: index) }
    }

    /// Moves to the same page in the middle rotation, with no animation. The user sees no change.
    private func recenterIfNeeded() {
        guard looping else { return }
        let margin = cycleLength * 10
        guard currentIndex < margin || currentIndex >= displayCount - margin else { return }
        let target = loopCenter + currentIndex % cycleLength
        let horizontal = options.direction == .horizontal
        let size = horizontal ? collectionView.bounds.width : collectionView.bounds.height
        collectionView.setContentOffset(
            CGPoint(x: horizontal ? size * CGFloat(target) : 0, y: horizontal ? 0 : size * CGFloat(target)),
            animated: false)
        collectionView.layoutIfNeeded()
        activate(index: target, notify: false)
    }

    /// Stops every page (for example when the screen is hidden).
    public func stopAll() {
        for case let cell as PageCell in collectionView.visibleCells { cell.stop() }
    }

    /// Plays the visible page again after `stopAll()`.
    public func resume() {
        guard currentIndex < displayCount else { return }
        activate(index: currentIndex, notify: false)
    }

    private func visiblePlayer() -> ShoplivePlayerView? {
        (collectionView.cellForItem(at: IndexPath(item: currentIndex, section: 0)) as? PageCell)?.player
    }

    private func activate(index: Int, notify: Bool = true) {
        guard index >= 0, index < displayCount else { return }
        currentIndex = index
        for case let cell as PageCell in collectionView.visibleCells {
            guard let path = collectionView.indexPath(for: cell) else { continue }
            if path.item == index {
                if options.autoPlay { cell.play(page(at: index).campaignKey, muted: isMuted) }
            } else {
                cell.stop()
            }
        }
        if notify { onPageChanged?(index % pages.count, page(at: index)) }
        loadMoreIfNeeded()
        notifyEndIfNeeded()
    }
}

// MARK: - Data source / delegate

extension ShopliveFeedView: UICollectionViewDataSource, UICollectionViewDelegate {
    public func collectionView(_ cv: UICollectionView, numberOfItemsInSection section: Int) -> Int { displayCount }

    public func collectionView(_ cv: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = cv.dequeueReusableCell(withReuseIdentifier: PageCell.reuseId, for: indexPath) as! PageCell
        cell.makePlayer = { [unowned self] in
            let player = ShoplivePlayerView(configuration: self.options.player)
            player.delegate = self
            return player
        }
        if indexPath.item == currentIndex, options.autoPlay {
            cell.play(page(at: indexPath.item).campaignKey, muted: isMuted)
        }
        return cell
    }

    public func collectionView(_ cv: UICollectionView, didEndDisplaying cell: UICollectionViewCell, forItemAt indexPath: IndexPath) {
        (cell as? PageCell)?.stop()
    }

    public func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) { settle(scrollView) }
    public func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) { settle(scrollView) }

    private func settle(_ scrollView: UIScrollView) {
        let horizontal = options.direction == .horizontal
        let size = max(horizontal ? scrollView.bounds.width : scrollView.bounds.height, 1)
        let offset = horizontal ? scrollView.contentOffset.x : scrollView.contentOffset.y
        let index = Int((offset / size).rounded())
        if index != currentIndex { activate(index: index) }
        recenterIfNeeded()
    }
}

// MARK: - Player events

extension ShopliveFeedView: @preconcurrency ShoplivePlayerDelegate {
    public func player(_ player: any ShoplivePlayerControlling, didReceive event: ShoplivePlayerEvent) {
        onPlayerEvent?(key(of: player), event)
    }

    public func player(_ player: any ShoplivePlayerControlling, didRequest request: ShoplivePlayerRequest) {
        onPlayerRequest?(key(of: player), request)
    }

    private func key(of player: any ShoplivePlayerControlling) -> String {
        for case let cell as PageCell in collectionView.visibleCells where cell.player === player {
            return cell.campaignKey ?? ""
        }
        return ""
    }
}

// MARK: - Page cell

private final class PageCell: UICollectionViewCell {
    static let reuseId = "ShopliveFeedView.PageCell"

    var makePlayer: (() -> ShoplivePlayerView)?
    private(set) var player: ShoplivePlayerView?
    private(set) var campaignKey: String?

    func play(_ key: String, muted: Bool) {
        if campaignKey == key, player != nil { return }
        let view: ShoplivePlayerView
        if let existing = player {
            view = existing
        } else if let made = makePlayer?() {
            made.frame = contentView.bounds
            made.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            contentView.addSubview(made)
            player = made
            view = made
        } else {
            return
        }
        campaignKey = key
        view.isMuted = muted
        view.play(campaignKey: key)
    }

    func stop() {
        player?.stop()
        campaignKey = nil
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        stop()
    }
}
