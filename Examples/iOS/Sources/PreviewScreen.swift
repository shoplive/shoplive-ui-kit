import UIKit
import ShoplivePlayerSDK
import ShopliveUIKit

final class PreviewScreen: UIViewController {
    private let preview = ShopliveCampaignPreviewView()
    private let status = UILabel()
    private var keys: [String] = []
    private var index = 0
    private var widthConstraint: NSLayoutConstraint!
    private var heightConstraint: NSLayoutConstraint!

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        preview.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(preview)
        status.numberOfLines = 0
        status.font = .systemFont(ofSize: 12)
        status.textColor = .secondaryLabel
        status.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(status)
        widthConstraint = preview.widthAnchor.constraint(equalToConstant: 200)
        heightConstraint = preview.heightAnchor.constraint(equalToConstant: 356)
        NSLayoutConstraint.activate([
            preview.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            preview.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            widthConstraint, heightConstraint,
            status.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            status.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            status.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -8),
        ])
        preview.onPlayerEvent = { [weak self] in self?.status.text = "event: \($0)" }
        installOptionsButton { [unowned self] in makePanel() }
        Sample.loadCampaigns { [weak self] result in
            switch result {
            case .success(let list):
                self?.keys = list.map(\.campaignKey)
                self?.status.text = "\(list.count) campaigns loaded. Open Options and press Play."
            case .failure(let e): self?.status.text = "load error: \(e)"
            }
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if isMovingFromParent { preview.stop() }
    }

    private func play() {
        guard keys.indices.contains(index) else { return }
        preview.stop()
        preview.play(campaignKey: keys[index])
    }

    private func makePanel() -> OptionsPanel {
        let p = OptionsPanel(title: "Preview options")
        let o = preview.options
        p.section("Sample")
        p.addStepper("Campaign index", 0, max(keys.count - 1, 0), index) { [unowned self] in index = $0 }
        p.addSlider("Width", 120, 360, Float(widthConstraint.constant), format: "%.0f") { [unowned self] in
            widthConstraint.constant = CGFloat($0)
        }
        p.addSlider("Height", 120, 600, Float(heightConstraint.constant), format: "%.0f") { [unowned self] in
            heightConstraint.constant = CGFloat($0)
        }
        p.section("Options")
        p.addSlider("Corner radius", 0, 60, Float(o.cornerRadius), format: "%.0f") { [unowned self] in
            preview.options.cornerRadius = CGFloat($0)
        }
        p.addSwitch("Muted", o.isMuted) { [unowned self] in preview.options.isMuted = $0 }
        p.addSegment("Resize mode", ["Default", "Fill", "Fit"], 1) { [unowned self] in
            preview.options.resizeMode = [ShopliveResizeMode.default, .fill, .fit][$0]
        }
        p.addSegment("Background", ["Black", "Gray", "White"], 0) { [unowned self] in
            preview.options.backgroundColor = [UIColor.black, .darkGray, .white][$0]
        }
        p.section("Actions")
        p.addButtons([("Play", { [unowned self] in play() }), ("Stop", { [unowned self] in preview.stop() })])
        return p
    }
}
