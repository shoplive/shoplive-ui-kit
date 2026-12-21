import UIKit
import ShoplivePlayerSDK

/// How the feed scrolls.
public enum ShopliveFeedScrollMode {
    /// One page for each swipe. The page snaps into place.
    case paging
    /// The feed flows by momentum, and the last page it reaches snaps into place.
    case momentum
}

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
        public var scrollMode: ShopliveFeedScrollMode = .paging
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
        /// A page counts as an impression after it stays visible this long (seconds). 0 means at once.
        public var impressionDwell: TimeInterval = 0
        /// Pages after the visible one that are loaded and played muted in advance, so they start with no buffering.
        /// The value is capped by `prefetchThreshold`. Use 0 to turn it off. Each warm page is one more running player.
        public var warmPages: Int = 1
        /// Player configuration applied to every page.
        public var player: ShoplivePlayerConfiguration = .default

        public init() {}
    }

    // MARK: Public

    public var options: Options { didSet { applyOptions() } }

    /// Called when the visible page changes.
    public var onPageChanged: ((_ index: Int, _ page: Page) -> Void)?
    /// Called when a page is shown to the user: it is the visible page and it stayed visible for
    /// `Options.impressionDwell`. Use it for impression logs. It is called once for each time the page is shown.
    public var onImpression: ((_ index: Int, _ page: Page) -> Void)?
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
        didSet { slots[currentIndex]?.player.isMuted = isMuted }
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

    /// A player and the campaign it plays. The feed owns the players, so a page can be warm before its cell exists.
    private final class Slot {
        let player: ShoplivePlayerView
        var key: String?
        init(player: ShoplivePlayerView) { self.player = player }
    }
    /// Players by page index. Only the visible page is unmuted. Warm pages stay muted.
    private var slots: [Int: Slot] = [:]
    private var idlePlayers: [ShoplivePlayerView] = []
    /// Holds warm players that have no visible cell yet. It lies outside the feed bounds, and the feed clips it.
    private let warmHost = UIView()
    private var isRecentering = false
    private var impressionWork: DispatchWorkItem?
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
        clipsToBounds = true
        warmHost.isUserInteractionEnabled = false
        addSubview(warmHost)
        layout.minimumLineSpacing = 0
        layout.minimumInteritemSpacing = 0
        collectionView.isPagingEnabled = true // changed by applyOptions()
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
        let momentum = options.scrollMode == .momentum
        // Momentum mode turns paging off and snaps in scrollViewWillEndDragging.
        collectionView.isPagingEnabled = !momentum
        collectionView.decelerationRate = momentum ? .normal : .fast
        collectionView.bounces = options.bounces
        collectionView.showsVerticalScrollIndicator = options.showsScrollIndicator && !horizontal
        collectionView.showsHorizontalScrollIndicator = options.showsScrollIndicator && horizontal
        collectionView.alwaysBounceVertical = options.bounces && !horizontal
        collectionView.alwaysBounceHorizontal = options.bounces && horizontal
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        warmHost.frame = CGRect(x: bounds.width, y: 0, width: bounds.width, height: bounds.height)
        for view in warmHost.subviews { view.frame = warmHost.bounds }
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
        releaseAllPlayers()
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
        // The page stays the same, so keep its player. Only its index changes.
        let delta = target - currentIndex
        slots = Dictionary(uniqueKeysWithValues: slots.map { ($0.key + delta, $0.value) })
        isRecentering = true
        defer { isRecentering = false }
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
        for slot in slots.values {
            slot.player.stop()
            slot.key = nil
        }
    }

    /// Plays the visible page again after `stopAll()`.
    public func resume() {
        guard currentIndex < displayCount else { return }
        activate(index: currentIndex, notify: false)
    }

    private func activate(index: Int, notify: Bool = true) {
        guard index >= 0, index < displayCount else { return }
        currentIndex = index
        reconcile()
        if notify {
            onPageChanged?(index % pages.count, page(at: index))
            notifyImpression(index)
        }
        loadMoreIfNeeded()
        notifyEndIfNeeded()
    }

    private func notifyImpression(_ index: Int) {
        impressionWork?.cancel()
        guard onImpression != nil else { return }
        let fire = { [weak self] in
            guard let self, self.currentIndex == index, index < self.displayCount else { return }
            self.onImpression?(index % self.pages.count, self.page(at: index))
        }
        if options.impressionDwell <= 0 {
            fire()
        } else {
            let work = DispatchWorkItem(block: fire)
            impressionWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + options.impressionDwell, execute: work)
        }
    }

    // MARK: Playback

    private var warmDistance: Int { max(0, min(options.warmPages, options.prefetchThreshold)) }

    /// Makes the players match the visible page: one unmuted player, warm muted players ahead, nothing else.
    private func reconcile() {
        guard options.autoPlay, !pages.isEmpty else { return }
        let ahead = (1..<(warmDistance + 1)).map { currentIndex + $0 }.filter { $0 < displayCount }
        let wanted = Set([currentIndex] + ahead)
        for index in slots.keys where !wanted.contains(index) { release(index) }
        // Mute the warm pages first, then set the visible page. No two pages are unmuted at the same time.
        for index in ahead { configure(index, muted: true) }
        configure(currentIndex, muted: isMuted)
    }

    private func configure(_ index: Int, muted: Bool) {
        let key = page(at: index).campaignKey
        let slot = slots[index] ?? makeSlot(for: index)
        slot.player.isMuted = muted
        if slot.key != key {
            slot.key = key
            slot.player.play(campaignKey: key)
        }
        attach(slot, to: index)
    }

    private func makeSlot(for index: Int) -> Slot {
        let player = idlePlayers.popLast() ?? {
            let made = ShoplivePlayerView(configuration: options.player)
            made.delegate = self
            return made
        }()
        let slot = Slot(player: player)
        slots[index] = slot
        return slot
    }

    private func release(_ index: Int) {
        guard let slot = slots.removeValue(forKey: index) else { return }
        slot.player.stop()
        slot.player.removeFromSuperview()
        idlePlayers.append(slot.player)
    }

    private func releaseAllPlayers() {
        for index in Array(slots.keys) { release(index) }
        idlePlayers.removeAll()
    }

    /// Shows the player in the cell of its page, or parks it in `warmHost` while the cell is not visible.
    private func attach(_ slot: Slot, to index: Int) {
        if let cell = collectionView.cellForItem(at: IndexPath(item: index, section: 0)) as? PageCell {
            cell.host(slot.player)
        } else if slot.player.superview !== warmHost {
            warmHost.addSubview(slot.player)
            slot.player.frame = warmHost.bounds
        }
    }
}

// MARK: - Data source / delegate

extension ShopliveFeedView: UICollectionViewDataSource, UICollectionViewDelegate {
    public func collectionView(_ cv: UICollectionView, numberOfItemsInSection section: Int) -> Int { displayCount }

    public func collectionView(_ cv: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = cv.dequeueReusableCell(withReuseIdentifier: PageCell.reuseId, for: indexPath) as! PageCell
        if let slot = slots[indexPath.item] { cell.host(slot.player) }
        return cell
    }

    public func collectionView(_ cv: UICollectionView, didEndDisplaying cell: UICollectionViewCell, forItemAt indexPath: IndexPath) {
        // The player is not stopped here. A warm page keeps playing, and `reconcile()` stops the others.
        if let slot = slots[indexPath.item], slot.player.superview === (cell as? PageCell)?.contentView {
            warmHost.addSubview(slot.player)
            slot.player.frame = warmHost.bounds
        }
    }

    public func scrollViewDidScroll(_ scrollView: UIScrollView) {
        // Follow the page that fills most of the screen. Audio and video switch together, before the scroll settles.
        guard !isRecentering, scrollView.isDragging || scrollView.isDecelerating else { return }
        // In momentum mode, wait until the feed stops. No page in the middle of a fling starts to play.
        if options.scrollMode == .momentum && scrollView.isDecelerating { return }
        let horizontal = options.direction == .horizontal
        let size = max(horizontal ? scrollView.bounds.width : scrollView.bounds.height, 1)
        let offset = horizontal ? scrollView.contentOffset.x : scrollView.contentOffset.y
        let index = min(max(Int((offset / size).rounded()), 0), displayCount - 1)
        if index != currentIndex { activate(index: index) }
    }

    public func scrollViewWillEndDragging(
        _ scrollView: UIScrollView, withVelocity velocity: CGPoint, targetContentOffset: UnsafeMutablePointer<CGPoint>
    ) {
        guard options.scrollMode == .momentum else { return }
        // Let the feed flow, then stop exactly on a page.
        let horizontal = options.direction == .horizontal
        let size = max(horizontal ? scrollView.bounds.width : scrollView.bounds.height, 1)
        let proposed = horizontal ? targetContentOffset.pointee.x : targetContentOffset.pointee.y
        let page = min(max((proposed / size).rounded(), 0), CGFloat(displayCount - 1))
        if horizontal { targetContentOffset.pointee.x = page * size } else { targetContentOffset.pointee.y = page * size }
        // The feed will pass other pages. Silence it until it stops.
        if Int(page) != currentIndex { for slot in slots.values { slot.player.isMuted = true } }
    }

    public func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if !decelerate { settle(scrollView) }
    }

    public func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) { settle(scrollView) }
    public func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) { settle(scrollView) }

    private func settle(_ scrollView: UIScrollView) {
        let horizontal = options.direction == .horizontal
        let size = max(horizontal ? scrollView.bounds.width : scrollView.bounds.height, 1)
        let offset = horizontal ? scrollView.contentOffset.x : scrollView.contentOffset.y
        let index = Int((offset / size).rounded())
        if index != currentIndex { activate(index: index) } else { reconcile() }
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
        slots.values.first { $0.player === player }?.key ?? ""
    }
}

// MARK: - Page cell

/// A page. It only shows the player that the feed gives it.
private final class PageCell: UICollectionViewCell {
    static let reuseId = "ShopliveFeedView.PageCell"

    func host(_ player: ShoplivePlayerView) {
        guard player.superview !== contentView else { return }
        player.frame = contentView.bounds
        player.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        contentView.addSubview(player)
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        // The feed owns the players. Take them out, and keep them playing.
        contentView.subviews.forEach { $0.removeFromSuperview() }
    }
}
