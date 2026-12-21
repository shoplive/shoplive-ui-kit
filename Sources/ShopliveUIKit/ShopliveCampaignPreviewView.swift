import UIKit
import ShoplivePlayerSDK

/// A small muted preview of a campaign, for example on top of a card.
///
/// It uses the SDK preview configuration. The host app must call `Shoplive.initialize(...)` first.
@MainActor
public final class ShopliveCampaignPreviewView: UIView {

    public struct Options {
        public var cornerRadius: CGFloat = 12
        public var backgroundColor: UIColor = .black
        public var isMuted = true
        public var resizeMode: ShopliveResizeMode = .fill
        /// Start playing as soon as `play(campaignKey:)` is called.
        public var player: ShoplivePlayerConfiguration = .preview
        public init() {}
    }

    public var options: Options { didSet { applyOptions() } }
    /// Player events.
    public var onPlayerEvent: ((ShoplivePlayerEvent) -> Void)?
    /// Player requests. The app must handle them.
    public var onPlayerRequest: ((ShoplivePlayerRequest) -> Void)?

    public private(set) var campaignKey: String?
    private var player: ShoplivePlayerView?

    public init(options: Options = Options()) {
        self.options = options
        super.init(frame: .zero)
        clipsToBounds = true
        applyOptions()
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private func applyOptions() {
        layer.cornerRadius = options.cornerRadius
        backgroundColor = options.backgroundColor
        player?.isMuted = options.isMuted
        player?.resizeMode = options.resizeMode
    }

    /// Starts the preview of a campaign.
    public func play(campaignKey: String) {
        if self.campaignKey == campaignKey, player != nil { return }
        let view = player ?? makePlayer()
        self.campaignKey = campaignKey
        view.isMuted = options.isMuted
        view.resizeMode = options.resizeMode
        view.play(campaignKey: campaignKey, options: .preview)
    }

    /// Stops the preview.
    public func stop() {
        player?.stop()
        campaignKey = nil
    }

    private func makePlayer() -> ShoplivePlayerView {
        let view = ShoplivePlayerView(configuration: options.player)
        view.delegate = self
        view.frame = bounds
        view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(view)
        player = view
        return view
    }
}

extension ShopliveCampaignPreviewView: @preconcurrency ShoplivePlayerDelegate {
    public func player(_ player: any ShoplivePlayerControlling, didReceive event: ShoplivePlayerEvent) {
        onPlayerEvent?(event)
    }

    public func player(_ player: any ShoplivePlayerControlling, didRequest request: ShoplivePlayerRequest) {
        onPlayerRequest?(request)
    }
}
