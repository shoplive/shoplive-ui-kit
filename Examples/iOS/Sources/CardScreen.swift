import UIKit
import ShoplivePlayerSDK
import ShopliveUIKit

final class CardScreen: UIViewController {
    private let card = ShopliveCampaignCardView()
    private let status = UILabel()
    private var items: [ShopliveCampaignListItem] = []
    private var index = 0
    private var widthConstraint: NSLayoutConstraint!

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        card.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(card)
        status.numberOfLines = 0
        status.font = .systemFont(ofSize: 12)
        status.textColor = .secondaryLabel
        status.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(status)
        widthConstraint = card.widthAnchor.constraint(equalToConstant: 220)
        NSLayoutConstraint.activate([
            card.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            card.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            widthConstraint,
            status.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            status.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            status.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -8),
        ])
        card.onActionTapped = { [weak self] in self?.status.text = "action: \($0.campaignKey)" }
        installOptionsButton { [unowned self] in makePanel() }
        Sample.loadCampaigns { [weak self] result in
            switch result {
            case .success(let list):
                self?.items = list
                self?.show(0)
                self?.status.text = "\(list.count) campaigns loaded"
            case .failure(let e): self?.status.text = "load error: \(e)"
            }
        }
    }

    private func show(_ i: Int) {
        guard !items.isEmpty else { return }
        index = max(0, min(i, items.count - 1))
        card.configure(with: items[index])
    }

    private func makePanel() -> OptionsPanel {
        let p = OptionsPanel(title: "Card options")
        p.section("Sample")
        p.addStepper("Campaign index", 0, max(items.count - 1, 0), index) { [unowned self] in show($0) }
        p.addSlider("Card width", 120, 360, Float(widthConstraint.constant), format: "%.0f") { [unowned self] in
            widthConstraint.constant = CGFloat($0)
        }
        addCardStyleRows(p, card.style) { [unowned self] in card.style = $0 }
        return p
    }
}
