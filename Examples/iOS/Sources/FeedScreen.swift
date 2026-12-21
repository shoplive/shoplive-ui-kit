import UIKit
import ShoplivePlayerSDK
import ShopliveUIKit

final class FeedScreen: UIViewController {
    private let feed = ShopliveFeedView()
    private let status = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        feed.frame = view.bounds
        feed.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(feed)
        status.textColor = .white
        status.font = .systemFont(ofSize: 12)
        status.numberOfLines = 0
        status.shadowColor = .black
        status.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(status)
        NSLayoutConstraint.activate([
            status.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            status.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
            status.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 4),
        ])
        feed.onImpression = { index, page in print("[impression] feed page \(index) \(page.campaignKey)") }
        feed.onPageChanged = { [weak self] index, page in self?.status.text = "page \(index) · \(page.campaignKey)" }
        feed.onLoadError = { [weak self] in self?.status.text = "load error: \($0)" }
        feed.onReachedEnd = { [weak self] in self?.status.text = "reached end (isInfinite = false)" }
        feed.onPlayerRequest = { _, request in
            if case .navigation(let url) = request { UIApplication.shared.open(url) }
        }
        installOptionsButton { [unowned self] in makePanel() }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if feed.pages.isEmpty { feed.reload() } else { feed.resume() }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if isMovingFromParent { feed.stopAll() }
    }

    private func makePanel() -> OptionsPanel {
        let p = OptionsPanel(title: "Feed options")
        let o = feed.options
        p.section("Layout")
        p.addSegment("Direction", ["Vertical", "Horizontal"], o.direction == .vertical ? 0 : 1) { [unowned self] in
            feed.options.direction = $0 == 0 ? .vertical : .horizontal
        }
        p.addSwitch("Scroll enabled", o.isScrollEnabled) { [unowned self] in feed.options.isScrollEnabled = $0 }
        p.addSwitch("Bounces", o.bounces) { [unowned self] in feed.options.bounces = $0 }
        p.addSwitch("Scroll indicator", o.showsScrollIndicator) { [unowned self] in feed.options.showsScrollIndicator = $0 }
        p.addSegment("Scroll mode", ["Paging", "Momentum"], o.scrollMode == .paging ? 0 : 1) { [unowned self] in
            feed.options.scrollMode = $0 == 0 ? .paging : .momentum
        }
        p.addSegment("Background", ["Black", "Gray", "White"], 0) { [unowned self] in
            feed.options.backgroundColor = [UIColor.black, .darkGray, .white][$0]
        }
        p.section("Loading")
        p.addSwitch("Infinite (loop at the end)", o.isInfinite) { [unowned self] in
            feed.options.isInfinite = $0
        }
        p.addStepper("Prefetch threshold", 0, 10, o.prefetchThreshold) { [unowned self] in
            feed.options.prefetchThreshold = $0
        }
        p.addStepper("Warm pages (muted, ahead)", 0, 3, o.warmPages) { [unowned self] in
            feed.options.warmPages = $0
        }
        p.addStepper("Page size (reload)", 1, 30, o.pageSize) { [unowned self] in
            feed.options.pageSize = $0; feed.reload()
        }
        p.addSegment("Order (reload)", ["Descending", "Ascending"], o.order == .descending ? 0 : 1) { [unowned self] in
            feed.options.order = $0 == 0 ? .descending : .ascending; feed.reload()
        }
        for (name, st) in [("On air", ShopliveCampaignListRequest.Status.onAir), ("Closed", .closed), ("Ready", .ready)] {
            p.addSwitch("Status: \(name) (reload)", o.statuses.contains(st)) { [unowned self] on in
                feed.options.statuses.removeAll { $0 == st }
                if on { feed.options.statuses.append(st) }
                feed.reload()
            }
        }
        p.addText("Own campaign keys (comma separated)", "key1,key2") { [unowned self] text in
            let keys = text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            feed.options.campaignKeys = keys.isEmpty ? nil : keys
            feed.reload()
        }
        p.section("Playback")
        p.addSwitch("Auto play", o.autoPlay) { [unowned self] in feed.options.autoPlay = $0 }
        p.addSwitch("Muted", feed.isMuted) { [unowned self] in feed.isMuted = $0 }
        p.section("Actions")
        p.addButtons([("Reload", { [unowned self] in feed.reload() }),
                      ("Stop all", { [unowned self] in feed.stopAll() }),
                      ("Resume", { [unowned self] in feed.resume() })])
        p.addButtons([("Go to first", { [unowned self] in feed.scrollTo(index: 0, animated: true) }),
                      ("Go to next", { [unowned self] in feed.scrollTo(index: feed.currentIndex + 1, animated: true) })])
        return p
    }
}
