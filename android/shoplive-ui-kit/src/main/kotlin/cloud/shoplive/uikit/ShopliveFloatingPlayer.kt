package cloud.shoplive.uikit

import android.content.Context
import cloud.shoplive.player.ShoplivePipPosition
import cloud.shoplive.player.ShoplivePlayOptions
import cloud.shoplive.player.ShoplivePlayer
import cloud.shoplive.player.ShoplivePlayerConfiguration
import cloud.shoplive.player.ShoplivePlayerControlling
import cloud.shoplive.player.ShoplivePlayerDelegate
import cloud.shoplive.player.ShoplivePlayerEvent
import cloud.shoplive.player.ShoplivePlayerPresentationStyle
import cloud.shoplive.player.ShoplivePlayerRequest

/**
 * A floating in-app picture-in-picture player. The user can keep browsing while it plays.
 *
 * The SDK draws the floating window. This class sets the PIP options and starts playback with
 * the PIP presentation style. The host app must call `Shoplive.initialize(...)` first.
 */
class ShopliveFloatingPlayer @JvmOverloads constructor(
    private val context: Context,
    var options: Options = Options(),
) {
    data class Options(
        val position: ShoplivePipPosition = ShoplivePipPosition.BOTTOM_RIGHT,
        /** Size of the floating window against the screen. */
        val scale: Float = ShoplivePlayerConfiguration.DEFAULT.pip.scale,
        val isDragOutToCloseEnabled: Boolean = true,
        val isMuted: Boolean = false,
    )

    /** Player events. */
    var onPlayerEvent: ((ShoplivePlayerEvent) -> Unit)? = null
    /** Player requests. The app must handle them. */
    var onPlayerRequest: ((ShoplivePlayerRequest) -> Unit)? = null

    var campaignKey: String? = null
        private set

    private var player: ShoplivePlayer? = null

    /** Shows the floating player for a campaign. */
    fun present(campaignKey: String) {
        val base = ShoplivePlayerConfiguration.DEFAULT
        val config = base.copy(
            pip = ShoplivePlayerConfiguration.PipOptions(
                isInAppPipEnabled = true,
                isOSPipEnabled = base.pip.isOSPipEnabled,
                backPressEntersPip = base.pip.backPressEntersPip,
                defaultPosition = options.position,
                scale = options.scale,
                aspectRatio = base.pip.aspectRatio,
                padding = base.pip.padding,
                isDragOutToCloseEnabled = options.isDragOutToCloseEnabled,
            ),
            sound = base.sound.copy(muteOnStart = options.isMuted),
        )
        player?.stop()
        val p = ShoplivePlayer(context.applicationContext).apply {
            configuration = config
            delegate = object : ShoplivePlayerDelegate {
                override fun onEvent(player: ShoplivePlayerControlling, event: ShoplivePlayerEvent) {
                    onPlayerEvent?.invoke(event)
                }

                override fun onRequest(player: ShoplivePlayerControlling, request: ShoplivePlayerRequest) {
                    onPlayerRequest?.invoke(request)
                }
            }
        }
        player = p
        this.campaignKey = campaignKey
        p.play(campaignKey, ShoplivePlayOptions(presentationStyle = ShoplivePlayerPresentationStyle.PIP))
    }

    /** Closes the floating player. */
    fun close() {
        player?.stop()
        player = null
        campaignKey = null
    }
}
