import UIKit
import ShoplivePlayerSDK
import ShopliveUIKit

final class ListScreen: UIViewController {
    private enum Mode: Int { case grid, list, carousel, upcoming, custom }
    private var mode = Mode.grid
    private var columns = 2
    private var itemWidth: CGFloat = 140
    private let list = ShopliveCampaignListView()
    private let status = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        list.frame = view.bounds
        list.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(list)
        status.font = .systemFont(ofSize: 12)
        status.textColor = .secondaryLabel
        status.numberOfLines = 0
        status.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(status)
        NSLayoutConstraint.activate([
            status.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            status.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
            status.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -4),
        ])
        list.onSelect = { [weak self] in self?.status.text = "selected \($0.campaignKey)" }
        list.onActionTapped = { [weak self] in self?.status.text = "action: \($0.title ?? $0.campaignKey)" }
        list.onLoadError = { [weak self] in self?.status.text = "load error: \($0)" }
        list.onLoaded = { [weak self] items, more in self?.status.text = "loaded \(items.count), hasMore=\(more)" }
        list.cardConfigurator = { card, item, index in /* cardConfigurator is open to your own changes */ }
        installOptionsButton { [unowned self] in makePanel() }
        applyMode()
    }

    /// Applies the layout of the selected mode and keeps the card style the user chose.
    private func applyMode() {
        var o = list.options
        switch mode {
        case .grid: o.layout = .grid(columns: columns)
        case .list: o.layout = .grid(columns: 1)
        case .carousel: o.layout = .carousel(itemWidth: itemWidth)
        case .upcoming:
            let card = o.card
            o = .upcoming(actionTitle: "알림 받기")
            o.card = card
            o.card.showsSchedule = true
            o.card.actionTitle = o.card.actionTitle ?? "알림 받기"
        case .custom: o.layout = .custom { Self.compositional() }
        }
        if mode != .upcoming { o.statuses = list.options.statuses; o.order = list.options.order }
        list.options = o
        list.reload()
    }

    private func makePanel() -> OptionsPanel {
        let p = OptionsPanel(title: "List options")
        let o = list.options
        p.section("Layout")
        p.addSegment("Preset", ["Grid", "List", "Carousel", "Upcoming", "Custom"], mode.rawValue) { [unowned self] in
            mode = Mode(rawValue: $0) ?? .grid; applyMode()
        }
        p.addStepper("Grid columns", 1, 4, columns) { [unowned self] in
            columns = $0; if mode == .grid { applyMode() }
        }
        p.addSlider("Carousel item width", 80, 260, Float(itemWidth), format: "%.0f") { [unowned self] in
            itemWidth = CGFloat($0); if mode == .carousel { applyMode() }
        }
        p.addSlider("Spacing", 0, 32, Float(o.spacing), format: "%.0f") { [unowned self] in list.options.spacing = CGFloat($0) }
        p.addSlider("Content inset", 0, 40, Float(o.contentInsets.left), format: "%.0f") { [unowned self] in
            list.options.contentInsets = UIEdgeInsets(top: CGFloat($0), left: CGFloat($0), bottom: CGFloat($0), right: CGFloat($0))
        }
        p.addSwitch("Pull to refresh", o.isRefreshEnabled) { [unowned self] in list.options.isRefreshEnabled = $0 }
        p.addSwitch("Scroll indicator", o.showsScrollIndicator) { [unowned self] in list.options.showsScrollIndicator = $0 }
        p.addSegment("Background", ["System", "Gray", "Black"], 0) { [unowned self] in
            list.options.backgroundColor = [UIColor.systemBackground, .systemGray5, .black][$0]
        }
        p.section("Loading")
        p.addStepper("Page size (reload)", 1, 40, o.pageSize) { [unowned self] in list.options.pageSize = $0; list.reload() }
        p.addStepper("Prefetch threshold", 0, 10, o.prefetchThreshold) { [unowned self] in list.options.prefetchThreshold = $0 }
        p.addSegment("Order (reload)", ["Descending", "Ascending"], o.order == .descending ? 0 : 1) { [unowned self] in
            list.options.order = $0 == 0 ? .descending : .ascending; list.reload()
        }
        for (name, st) in [("On air", ShopliveCampaignListRequest.Status.onAir), ("Closed", .closed), ("Ready", .ready)] {
            p.addSwitch("Status: \(name) (reload)", o.statuses.contains(st)) { [unowned self] on in
                list.options.statuses.removeAll { $0 == st }
                if on { list.options.statuses.append(st) }
                list.reload()
            }
        }
        addCardStyleRows(p, o.card) { [unowned self] in list.options.card = $0 }
        p.section("Actions")
        p.addButtons([("Reload", { [unowned self] in list.reload() })])
        return p
    }

    /// A wide card on top, then two small cards. Built with UICollectionViewCompositionalLayout.
    private static func compositional() -> UICollectionViewLayout {
        UICollectionViewCompositionalLayout { _, env in
            let w = env.container.effectiveContentSize.width - 32
            let bigH = ShopliveCampaignCardView.height(forWidth: w, style: .init())
            let smallH = ShopliveCampaignCardView.height(forWidth: (w - 12) / 2, style: .init())
            let big = NSCollectionLayoutItem(layoutSize: .init(widthDimension: .fractionalWidth(1), heightDimension: .absolute(bigH)))
            let small = NSCollectionLayoutItem(layoutSize: .init(widthDimension: .fractionalWidth(0.5), heightDimension: .absolute(smallH)))
            let row = NSCollectionLayoutGroup.horizontal(
                layoutSize: .init(widthDimension: .fractionalWidth(1), heightDimension: .absolute(smallH)), subitems: [small, small])
            row.interItemSpacing = .fixed(12)
            let group = NSCollectionLayoutGroup.vertical(
                layoutSize: .init(widthDimension: .fractionalWidth(1), heightDimension: .absolute(bigH + smallH + 12)), subitems: [big, row])
            group.interItemSpacing = .fixed(12)
            let section = NSCollectionLayoutSection(group: group)
            section.interGroupSpacing = 12
            section.contentInsets = .init(top: 12, leading: 16, bottom: 12, trailing: 16)
            return section
        }
    }
}
