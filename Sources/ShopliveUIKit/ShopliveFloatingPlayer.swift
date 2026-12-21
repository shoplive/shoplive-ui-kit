import UIKit
import ShoplivePlayerSDK

/// A floating in-app picture-in-picture player. The user can keep browsing while it plays.
///
/// The SDK draws the floating window. This class sets the PIP options and starts playback
/// with the PIP presentation style. The host app must call `Shoplive.initialize(...)` first.
@MainActor
public final class ShopliveFloatingPlayer {

    public struct Options {
        public var position: ShoplivePipPosition = .bottomRight
        /// Size of the floating window against the screen.
        public var scale: CGFloat = ShoplivePlayerConfiguration().pip.scale
        public var padding: UIEdgeInsets = ShoplivePlayerConfiguration().pip.padding
        public var isDragOutToCloseEnabled = true
        public var isMuted = false
        public var isCloseButtonHidden = false
        public var isRestoreButtonHidden = false
        /// Window that hosts the floating player. `nil` lets the SDK choose.
        public var windowProvider: (() -> UIWindow?)? = nil
        public init() {}
    }

    public var options: Options
    /// Player events.
    public var onPlayerEvent: ((ShoplivePlayerEvent) -> Void)?
    /// Player requests. The app must handle them.
    public var onPlayerRequest: ((ShoplivePlayerRequest) -> Void)?
    /// Called when the player closes.
    public var onClosed: ((ShopliveCloseReason) -> Void)?

    public private(set) var campaignKey: String?
    private var player: ShoplivePlayerView?
    private let bridge = Bridge()

    public init(options: Options = Options()) {
        self.options = options
        bridge.owner = self
    }

    /// Shows the floating player for a campaign.
    public func present(campaignKey: String) {
        var config = ShoplivePlayerConfiguration.default
        config.pip.isInAppPipEnabled = true
        config.pip.defaultPosition = options.position
        config.pip.scale = options.scale
        config.pip.padding = options.padding
        config.pip.isDragOutToCloseEnabled = options.isDragOutToCloseEnabled
        config.pip.closeButton.isHidden = options.isCloseButtonHidden
        config.pip.restoreButton.isHidden = options.isRestoreButtonHidden
        config.pip.windowProvider = options.windowProvider
        config.sound.muteOnStart = options.isMuted

        let view = ShoplivePlayerView(configuration: config)
        view.delegate = bridge
        player?.close()
        player = view
        self.campaignKey = campaignKey
        view.play(campaignKey: campaignKey, options: ShoplivePlayOptions(presentationStyle: .pip))
    }

    /// Closes the floating player.
    public func close() {
        player?.close()
        player = nil
        campaignKey = nil
    }

    private final class Bridge: ShoplivePlayerDelegate {
        weak var owner: ShopliveFloatingPlayer?

        func player(_ player: any ShoplivePlayerControlling, didReceive event: ShoplivePlayerEvent) {
            MainActor.assumeIsolated {
                owner?.onPlayerEvent?(event)
                // A replaced player closes later. Ignore it, or it would clear the new player.
                if case .stateChanged(.closed(let reason)) = event,
                   let current = owner?.player, current === player as AnyObject {
                    owner?.player = nil
                    owner?.campaignKey = nil
                    owner?.onClosed?(reason)
                }
            }
        }

        func player(_ player: any ShoplivePlayerControlling, didRequest request: ShoplivePlayerRequest) {
            MainActor.assumeIsolated { owner?.onPlayerRequest?(request) }
        }
    }
}
