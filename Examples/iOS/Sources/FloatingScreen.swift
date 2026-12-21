import UIKit
import ShoplivePlayerSDK
import ShopliveUIKit

final class FloatingScreen: UIViewController {
    private let floating = ShopliveFloatingPlayer()
    private let status = UILabel()
    private var keys: [String] = []
    private var index = 0
    private var vertical = 2    // 0 top, 1 middle, 2 bottom
    private var horizontal = 2  // 0 left, 1 center, 2 right

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        status.numberOfLines = 0
        status.font = .systemFont(ofSize: 13)
        status.textColor = .secondaryLabel
        status.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(status)
        NSLayoutConstraint.activate([
            status.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            status.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            status.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
        ])
        floating.onPlayerEvent = { [weak self] in self?.status.text = "event: \($0)" }
        floating.onClosed = { [weak self] in self?.status.text = "closed: \($0)" }
        installOptionsButton { [unowned self] in makePanel() }
        Sample.loadCampaigns { [weak self] result in
            switch result {
            case .success(let list):
                self?.keys = list.map(\.campaignKey)
                self?.status.text = "\(list.count) campaigns loaded. Open Options and press Present."
            case .failure(let e): self?.status.text = "load error: \(e)"
            }
        }
    }

    private var position: ShoplivePipPosition {
        switch (vertical, horizontal) {
        case (0, 0): return .topLeft
        case (0, 1): return .topCenter
        case (0, _): return .topRight
        case (1, 0): return .middleLeft
        case (1, 1): return .middleCenter
        case (1, _): return .middleRight
        case (_, 0): return .bottomLeft
        case (_, 1): return .bottomCenter
        default: return .bottomRight
        }
    }

    private func makePanel() -> OptionsPanel {
        let p = OptionsPanel(title: "Floating options")
        let o = floating.options
        p.section("Sample")
        p.addStepper("Campaign index", 0, max(keys.count - 1, 0), index) { [unowned self] in index = $0 }
        p.section("Options (applied at the next Present)")
        p.addSegment("Vertical position", ["Top", "Middle", "Bottom"], vertical) { [unowned self] in
            vertical = $0; floating.options.position = position
        }
        p.addSegment("Horizontal position", ["Left", "Center", "Right"], horizontal) { [unowned self] in
            horizontal = $0; floating.options.position = position
        }
        p.addSlider("Scale", 0.1, 0.8, Float(o.scale), format: "%.2f") { [unowned self] in floating.options.scale = CGFloat($0) }
        p.addSwitch("Drag out to close", o.isDragOutToCloseEnabled) { [unowned self] in floating.options.isDragOutToCloseEnabled = $0 }
        p.addSwitch("Muted", o.isMuted) { [unowned self] in floating.options.isMuted = $0 }
        p.addSwitch("Hide close button", o.isCloseButtonHidden) { [unowned self] in floating.options.isCloseButtonHidden = $0 }
        p.addSwitch("Hide restore button", o.isRestoreButtonHidden) { [unowned self] in floating.options.isRestoreButtonHidden = $0 }
        p.section("Actions")
        p.addButtons([
            ("Present", { [unowned self] in
                guard keys.indices.contains(index) else { return }
                floating.present(campaignKey: keys[index])
            }),
            ("Close", { [unowned self] in floating.close() }),
        ])
        return p
    }
}
