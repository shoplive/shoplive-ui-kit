package cloud.shoplive.uikit

import android.content.Context
import android.view.ViewGroup
import android.widget.FrameLayout
import androidx.recyclerview.widget.RecyclerView
import androidx.viewpager2.widget.ViewPager2
import cloud.shoplive.core.publicsurface.ShopliveError
import cloud.shoplive.player.ShopliveCampaignListCallback
import cloud.shoplive.player.ShopliveCampaignListItem
import cloud.shoplive.player.ShopliveCampaignListRequest
import cloud.shoplive.player.ShopliveCampaignListResponse
import cloud.shoplive.player.ShopliveCancellable
import cloud.shoplive.player.ShoplivePlayOptions
import cloud.shoplive.player.ShoplivePlayerAPI
import cloud.shoplive.player.ShoplivePlayerConfiguration
import cloud.shoplive.player.ShoplivePlayerControlling
import cloud.shoplive.player.ShoplivePlayerDelegate
import cloud.shoplive.player.ShoplivePlayerEvent
import cloud.shoplive.player.ShoplivePlayerRequest
import cloud.shoplive.player.ShoplivePlayerView

/** Scroll direction of [ShopliveFeedView]. */
enum class ShopliveFeedDirection { VERTICAL, HORIZONTAL }

/**
 * A paging feed of Shoplive campaigns. Each page hosts one [ShoplivePlayerView].
 *
 * - Scroll direction is set with [Options.direction] (vertical or horizontal).
 * - Only the visible page plays; the other pages stop.
 * - Campaigns come from [ShoplivePlayerAPI.getCampaigns], page by page, or from your own
 *   [Options.campaignKeys]. The next page is requested before the user reaches the end.
 * - [Options.isInfinite] decides what happens at the end: start over, or stop and call
 *   [onReachedEnd].
 *
 * The host app must call `Shoplive.initialize(...)` before [reload].
 */
class ShopliveFeedView @JvmOverloads constructor(
    context: Context,
    options: Options = Options(),
) : FrameLayout(context) {

    /** One page of the feed. */
    data class Page(
        val campaignKey: String,
        /** The list item from the server. `null` when the page came from [Options.campaignKeys]. */
        val campaign: ShopliveCampaignListItem?,
    )

    data class Options(
        // Layout
        val direction: ShopliveFeedDirection = ShopliveFeedDirection.VERTICAL,
        val isScrollEnabled: Boolean = true,
        val backgroundColor: Int = 0xFF000000.toInt(),

        // Data source
        /** Own campaign keys. When set, the server list is not requested. */
        val campaignKeys: List<String>? = null,
        /** Campaigns per request (server list only). */
        val pageSize: Int = 10,
        val statuses: List<ShopliveCampaignListRequest.Status> =
            listOf(ShopliveCampaignListRequest.Status.ONAIR, ShopliveCampaignListRequest.Status.CLOSED),
        val order: ShopliveCampaignListRequest.Order = ShopliveCampaignListRequest.Order.DESCENDING,

        // Loading
        /** Request the next page when this many pages remain. Use 0 to request only at the last page. */
        val prefetchThreshold: Int = 3,
        /** `true`: start again from the first page at the end. `false`: stop and call [onReachedEnd]. */
        val isInfinite: Boolean = true,

        // Playback
        /** Start playing when a page becomes visible. */
        val autoPlay: Boolean = true,
        val muteOnStart: Boolean = true,
        /**
         * Pages after the visible one that are loaded and played muted in advance, so they start with no buffering.
         * The value is capped by [prefetchThreshold]. Use 0 to turn it off. Each warm page is one more running player.
         */
        val warmPages: Int = 1,
        /** Player configuration applied to every page. */
        val player: ShoplivePlayerConfiguration = ShoplivePlayerConfiguration.DEFAULT,
    )

    /** Changing direction, scrolling or background applies at once. Call [reload] after changing data options. */
    var options: Options = options
        set(value) {
            field = value
            applyOptions()
        }

    /** Called when the visible page changes. */
    var onPageChanged: ((index: Int, page: Page) -> Unit)? = null
    /** Player events of every page. */
    var onPlayerEvent: ((campaignKey: String, event: ShoplivePlayerEvent) -> Unit)? = null
    /** Player requests (navigation, coupon, custom action). The app must handle them. */
    var onPlayerRequest: ((campaignKey: String, request: ShoplivePlayerRequest) -> Unit)? = null
    /** Called when loading a page fails. */
    var onLoadError: ((ShopliveError) -> Unit)? = null
    /** Called once the last page is loaded and [Options.isInfinite] is false. */
    var onReachedEnd: (() -> Unit)? = null

    var isMuted: Boolean = options.muteOnStart
        set(value) {
            field = value
            currentHolder()?.player?.isMuted = value
        }

    var currentIndex: Int = 0
        private set

    val pages: List<Page> get() = items

    private val items = mutableListOf<Page>()
    private var nextPage = ShopliveCampaignListRequest.MIN_PAGE
    private var exhausted = false
    private var reachedEndSent = false

    private var recentering = false

    /** True when every page is loaded and the feed rotates them. */
    private val looping get() = options.isInfinite && exhausted && items.isNotEmpty()

    private val displayCount get() = if (looping) cycleLength * LOOP_BLOCKS else items.size

    /** Views in one rotation: the page count, repeated until it is at least [MIN_CYCLE]. */
    private val cycleLength get() = items.size * ((MIN_CYCLE + items.size - 1) / items.size)
    private val loopCenter get() = cycleLength * LOOP_BLOCKS / 2
    private fun pageAt(index: Int) = items[index % items.size]

    private companion object {
        /** A short list is repeated up to this many views, so the next view is ready before the user swipes. */
        const val MIN_CYCLE = 4

        /** The rotation is laid out this many times. The feed jumps back to the middle near an edge. */
        const val LOOP_BLOCKS = 100
    }
    private var loading: ShopliveCancellable? = null
    private var generation = 0

    private val pageAdapter = PageAdapter()
    private val pager = ViewPager2(context).apply {
        offscreenPageLimit = 1 // raised in applyOptions() to keep the warm pages attached
        adapter = pageAdapter
        registerOnPageChangeCallback(object : ViewPager2.OnPageChangeCallback() {
            override fun onPageSelected(position: Int) {
                if (position != currentIndex) activate(position, notify = !recentering)
            }

            override fun onPageScrolled(position: Int, positionOffset: Float, positionOffsetPixels: Int) {
                // Follow the page that fills most of the screen. Audio and video switch together, before the scroll settles.
                if (recentering) return
                val dominant = if (positionOffset >= 0.5f) position + 1 else position
                if (dominant != currentIndex && dominant in 0 until displayCount) activate(dominant)
            }

            override fun onPageScrollStateChanged(state: Int) {
                if (state == ViewPager2.SCROLL_STATE_IDLE) recenterIfNeeded()
            }
        })
    }

    init {
        addView(pager, LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT))
        applyOptions()
    }

    private fun applyOptions() {
        pager.orientation = if (options.direction == ShopliveFeedDirection.HORIZONTAL)
            ViewPager2.ORIENTATION_HORIZONTAL else ViewPager2.ORIENTATION_VERTICAL
        pager.isUserInputEnabled = options.isScrollEnabled
        pager.offscreenPageLimit = maxOf(1, warmDistance)
        setBackgroundColor(options.backgroundColor)
    }

    /** Clears the feed and loads the first page. */
    fun reload() {
        generation++
        loading?.cancel()
        loading = null
        items.clear()
        nextPage = ShopliveCampaignListRequest.MIN_PAGE
        exhausted = false
        reachedEndSent = false
        currentIndex = 0
        pageAdapter.notifyDataSetChanged()
        pager.setCurrentItem(0, false)
        loadNextPage()
    }

    /** Scrolls to a page. */
    fun scrollTo(index: Int, smooth: Boolean = true) {
        if (index !in items.indices) return
        // In a rotating feed, go to the nearest view of that page in the current rotation.
        val target = if (looping) currentIndex - currentIndex % cycleLength + index else index
        pager.setCurrentItem(target, smooth)
    }

    /** Stops every page (for example when the screen is hidden). */
    fun stopAll() {
        recycler()?.let { r ->
            for (i in 0 until r.childCount) (r.getChildViewHolder(r.getChildAt(i)) as? PageHolder)?.stop()
        }
    }

    /** Plays the visible page again after [stopAll]. */
    fun resume() = activate(currentIndex, notify = false)

    private fun loadNextPage() {
        if (loading != null || exhausted) return
        options.campaignKeys?.let { keys ->
            // Keys are a fixed list: load them once, then the feed is complete.
            append(keys.map { Page(it, null) }, isLast = true)
            return
        }
        val token = generation
        val request = ShopliveCampaignListRequest(nextPage, options.pageSize, options.statuses, options.order)
        loading = ShoplivePlayerAPI.getCampaigns(request, object : ShopliveCampaignListCallback {
            override fun onSuccess(response: ShopliveCampaignListResponse) {
                post { if (token == generation) didLoad(response) }
            }

            override fun onFailure(error: ShopliveError) {
                post {
                    if (token != generation) return@post
                    loading = null
                    onLoadError?.invoke(error)
                }
            }
        })
    }

    private fun didLoad(response: ShopliveCampaignListResponse) {
        loading = null
        val atEnd = !response.hasMore
        if (!atEnd) nextPage++
        append(response.campaigns.map { Page(it.campaignKey, it) }, isLast = atEnd)
    }

    /** Calls [onReachedEnd] once, when the user is on the last page of a finite feed. */
    private fun notifyEndIfNeeded() {
        if (!exhausted || options.isInfinite || reachedEndSent) return
        if (items.isNotEmpty() && currentIndex != items.size - 1) return
        reachedEndSent = true
        onReachedEnd?.invoke()
    }

    /** Adds pages. [isLast] sets exhausted first, so the last response never triggers another request. */
    private fun append(newPages: List<Page>, isLast: Boolean) {
        val before = displayCount
        items.addAll(newPages)
        exhausted = isLast
        val after = displayCount
        if (after > before) pageAdapter.notifyItemRangeInserted(before, after - before)
        if (before == 0 && after > 0) {
            pager.setCurrentItem(0, false)
            activate(0)
        }
        if (before > 0) recenterIfNeeded() // the feed starts to rotate
        notifyEndIfNeeded()
    }

    /** Moves to the same page in the middle rotation, with no animation. The user sees no change. */
    private fun recenterIfNeeded() {
        if (!looping) return
        val margin = cycleLength * 10
        if (currentIndex >= margin && currentIndex < displayCount - margin) return
        recentering = true
        pager.setCurrentItem(loopCenter + currentIndex % cycleLength, false)
        recentering = false
    }

    private fun recycler(): RecyclerView? = pager.getChildAt(0) as? RecyclerView

    private fun activate(index: Int, notify: Boolean = true) {
        if (index !in 0 until displayCount) return
        currentIndex = index
        reconcile()
        if (notify) onPageChanged?.invoke(index % items.size, pageAt(index))
        if (!exhausted && index >= items.size - 1 - options.prefetchThreshold) loadNextPage()
        notifyEndIfNeeded()
    }

    private val warmDistance get() = maxOf(0, minOf(options.warmPages, options.prefetchThreshold))

    /** Makes the players match the visible page: one unmuted player, warm muted players ahead, nothing else. */
    private fun reconcile() {
        val r = recycler() ?: return
        val holders = (0 until r.childCount).mapNotNull { r.getChildViewHolder(r.getChildAt(it)) as? PageHolder }
        // Handle the other pages first (stop or mute), then set the visible page. No two pages are unmuted at once.
        holders.filter { it.bindingAdapterPosition != currentIndex }.forEach { applyPlayback(it, it.bindingAdapterPosition) }
        holders.firstOrNull { it.bindingAdapterPosition == currentIndex }?.let { applyPlayback(it, currentIndex) }
    }

    private fun applyPlayback(holder: PageHolder, position: Int) {
        if (position == RecyclerView.NO_POSITION || position !in 0 until displayCount || !options.autoPlay) {
            holder.stop()
            return
        }
        when (position) {
            currentIndex -> holder.play(pageAt(position).campaignKey, isMuted)
            in currentIndex + 1..currentIndex + warmDistance -> holder.play(pageAt(position).campaignKey, true)
            else -> holder.stop()
        }
    }

    private fun currentHolder(): PageHolder? =
        recycler()?.findViewHolderForAdapterPosition(currentIndex) as? PageHolder

    override fun onDetachedFromWindow() {
        loading?.cancel()
        loading = null
        super.onDetachedFromWindow()
    }

    // region Adapter

    private inner class PageAdapter : RecyclerView.Adapter<PageHolder>() {
        override fun getItemCount() = displayCount

        override fun onCreateViewHolder(parent: ViewGroup, viewType: Int): PageHolder {
            val player = ShoplivePlayerView(parent.context).apply {
                layoutParams = ViewGroup.LayoutParams(
                    ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT)
                configuration = options.player
            }
            val holder = PageHolder(player)
            player.delegate = object : ShoplivePlayerDelegate {
                override fun onEvent(player: ShoplivePlayerControlling, event: ShoplivePlayerEvent) {
                    onPlayerEvent?.invoke(holder.campaignKey.orEmpty(), event)
                }

                override fun onRequest(player: ShoplivePlayerControlling, request: ShoplivePlayerRequest) {
                    onPlayerRequest?.invoke(holder.campaignKey.orEmpty(), request)
                }
            }
            return holder
        }

        override fun onBindViewHolder(holder: PageHolder, position: Int) {
            applyPlayback(holder, position)
        }

        override fun onViewRecycled(holder: PageHolder) = holder.stop()
    }

    private class PageHolder(val player: ShoplivePlayerView) : RecyclerView.ViewHolder(player) {
        var campaignKey: String? = null
            private set

        fun play(key: String, muted: Boolean) {
            player.isMuted = muted
            if (campaignKey == key) return // already playing: only the mute state changes
            campaignKey = key
            player.play(key, ShoplivePlayOptions.DEFAULT)
        }

        fun stop() {
            if (campaignKey == null) return
            campaignKey = null
            player.stop()
        }
    }

    // endregion
}
