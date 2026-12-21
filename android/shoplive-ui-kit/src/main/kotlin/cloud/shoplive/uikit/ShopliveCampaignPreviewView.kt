package cloud.shoplive.uikit

import android.content.Context
import android.graphics.Outline
import android.view.View
import android.view.ViewOutlineProvider
import android.widget.FrameLayout
import cloud.shoplive.player.ShopliveResizeMode
import cloud.shoplive.player.ShoplivePlayOptions
import cloud.shoplive.player.ShoplivePlayerConfiguration
import cloud.shoplive.player.ShoplivePlayerControlling
import cloud.shoplive.player.ShoplivePlayerDelegate
import cloud.shoplive.player.ShoplivePlayerEvent
import cloud.shoplive.player.ShoplivePlayerRequest
import cloud.shoplive.player.ShoplivePlayerView

/**
 * A small muted preview of a campaign, for example on top of a card.
 *
 * It uses the SDK preview configuration. The host app must call `Shoplive.initialize(...)` first.
 */
class ShopliveCampaignPreviewView @JvmOverloads constructor(
    context: Context,
    options: Options = Options(),
) : FrameLayout(context) {

    data class Options(
        val cornerRadiusDp: Float = 12f,
        val backgroundColor: Int = 0xFF000000.toInt(),
        val isMuted: Boolean = true,
        val resizeMode: ShopliveResizeMode = ShopliveResizeMode.FILL,
        val player: ShoplivePlayerConfiguration = ShoplivePlayerConfiguration.PREVIEW,
    )

    var options: Options = options
        set(value) {
            field = value
            applyOptions()
        }

    /** Player events. */
    var onPlayerEvent: ((ShoplivePlayerEvent) -> Unit)? = null
    /** Player requests. The app must handle them. */
    var onPlayerRequest: ((ShoplivePlayerRequest) -> Unit)? = null

    var campaignKey: String? = null
        private set

    private var player: ShoplivePlayerView? = null

    init {
        clipToOutline = true
        applyOptions()
    }

    private fun applyOptions() {
        val radius = options.cornerRadiusDp * resources.displayMetrics.density
        outlineProvider = object : ViewOutlineProvider() {
            override fun getOutline(view: View, outline: Outline) {
                outline.setRoundRect(0, 0, view.width, view.height, radius)
            }
        }
        setBackgroundColor(options.backgroundColor)
        player?.isMuted = options.isMuted
        player?.resizeMode = options.resizeMode
    }

    /** Starts the preview of a campaign. */
    fun play(campaignKey: String) {
        if (this.campaignKey == campaignKey && player != null) return
        val view = player ?: makePlayer()
        this.campaignKey = campaignKey
        view.isMuted = options.isMuted
        view.resizeMode = options.resizeMode
        view.play(campaignKey, ShoplivePlayOptions.DEFAULT)
    }

    /** Stops the preview. */
    fun stop() {
        player?.stop()
        campaignKey = null
    }

    private fun makePlayer(): ShoplivePlayerView {
        val view = ShoplivePlayerView(context).apply {
            configuration = options.player
            delegate = object : ShoplivePlayerDelegate {
                override fun onEvent(player: ShoplivePlayerControlling, event: ShoplivePlayerEvent) {
                    onPlayerEvent?.invoke(event)
                }

                override fun onRequest(player: ShoplivePlayerControlling, request: ShoplivePlayerRequest) {
                    onPlayerRequest?.invoke(request)
                }
            }
        }
        addView(view, LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT))
        player = view
        return view
    }

    override fun onDetachedFromWindow() {
        stop()
        super.onDetachedFromWindow()
    }
}
