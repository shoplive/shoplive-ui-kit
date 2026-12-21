package cloud.shoplive.uikit

import android.content.Context
import android.graphics.Rect
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import androidx.recyclerview.widget.GridLayoutManager
import androidx.recyclerview.widget.LinearLayoutManager
import androidx.recyclerview.widget.StaggeredGridLayoutManager
import androidx.recyclerview.widget.RecyclerView
import androidx.swiperefreshlayout.widget.SwipeRefreshLayout
import cloud.shoplive.core.publicsurface.ShopliveError
import cloud.shoplive.player.ShopliveCampaignListCallback
import cloud.shoplive.player.ShopliveCampaignListItem
import cloud.shoplive.player.ShopliveCampaignListRequest
import cloud.shoplive.player.ShopliveCampaignListResponse
import cloud.shoplive.player.ShopliveCancellable
import cloud.shoplive.player.ShoplivePlayerAPI

/**
 * A scrolling list of campaign cards: grid, single column list or horizontal carousel.
 *
 * Campaigns come from [ShoplivePlayerAPI.getCampaigns], page by page. The next page is requested
 * before the user reaches the end. Use [Options.upcoming] for a list of scheduled broadcasts.
 * The host app must call `Shoplive.initialize(...)` first.
 */
class ShopliveCampaignListView @JvmOverloads constructor(
    context: Context,
    options: Options = Options(),
) : FrameLayout(context) {

    sealed class Layout {
        /** `columns = 1` is a single column list. */
        data class Grid(val columns: Int = 2) : Layout()
        /** Horizontal row of cards with a fixed card width. */
        data class Carousel(val itemWidthDp: Int = 140) : Layout()
        /**
         * Your own [RecyclerView.LayoutManager], for example a `StaggeredGridLayoutManager` or a
         * `GridLayoutManager` with a `SpanSizeLookup`. The factory runs each time the layout is applied.
         * [itemWidthDp] sets a fixed card width. `null` lets the layout manager decide.
         */
        class Custom(
            val itemWidthDp: Int? = null,
            val layoutManager: (Context) -> RecyclerView.LayoutManager,
        ) : Layout()
    }

    data class Options(
        val layout: Layout = Layout.Grid(2),
        val spacingDp: Int = 12,
        val contentPaddingDp: Int = 16,
        val backgroundColor: Int = 0xFFFFFFFF.toInt(),
        /** Pull to refresh. Ignored in the carousel layout. */
        val isRefreshEnabled: Boolean = true,

        // Data source
        val pageSize: Int = 20,
        val statuses: List<ShopliveCampaignListRequest.Status> =
            listOf(ShopliveCampaignListRequest.Status.ONAIR, ShopliveCampaignListRequest.Status.CLOSED),
        val order: ShopliveCampaignListRequest.Order = ShopliveCampaignListRequest.Order.DESCENDING,
        /** Request the next page when this many items remain. */
        val prefetchThreshold: Int = 4,

        // Impression log
        /** A card counts as an impression when this share of it is visible (0 to 1). */
        val impressionVisibleRatio: Float = 0.5f,
        /** ...and stays visible this long. 0 means at once. */
        val impressionDwellMillis: Long = 0L,

        val card: ShopliveCampaignCardView.Style = ShopliveCampaignCardView.Style(),
    ) {
        companion object {
            /** Scheduled broadcasts: not started yet, soonest first, with the schedule and an action button. */
            @JvmStatic
            @JvmOverloads
            fun upcoming(actionTitle: String? = "알림 받기") = Options(
                layout = Layout.Grid(1),
                statuses = listOf(ShopliveCampaignListRequest.Status.READY),
                order = ShopliveCampaignListRequest.Order.ASCENDING,
                card = ShopliveCampaignCardView.Style(
                    showsSchedule = true, showsMetrics = false, actionTitle = actionTitle),
            )
        }
    }

    /** Applies layout and style at once. Call [reload] after changing data options. */
    var options: Options = options
        set(value) {
            field = value
            applyOptions()
        }

    /**
     * The RecyclerView. Use it for anything the options do not cover, for example
     * `addItemDecoration`, `setRecycledViewPool` or `itemAnimator`.
     */
    val recyclerView: RecyclerView get() = recycler

    /** Called for every card before it is shown. Change the card here, for example to add a badge. */
    var cardConfigurator: ((card: ShopliveCampaignCardView, item: ShopliveCampaignListItem, position: Int) -> Unit)? = null

    /** Called when a card is tapped. Use it for click logs. */
    var onSelect: ((ShopliveCampaignListItem) -> Unit)? = null

    /**
     * Called when a card is shown to the user, once for each item after each [reload].
     * Set [Options.impressionVisibleRatio] and [Options.impressionDwellMillis] to define "shown". Use it for impression logs.
     */
    var onImpression: ((item: ShopliveCampaignListItem, index: Int) -> Unit)? = null
    /** Called when the card action button is tapped. */
    var onActionTapped: ((ShopliveCampaignListItem) -> Unit)? = null
    var onLoadError: ((ShopliveError) -> Unit)? = null
    /** Called after each page is loaded. */
    var onLoaded: ((items: List<ShopliveCampaignListItem>, hasMore: Boolean) -> Unit)? = null

    val items: List<ShopliveCampaignListItem> get() = data

    private val data = mutableListOf<ShopliveCampaignListItem>()
    private var nextPage = ShopliveCampaignListRequest.MIN_PAGE
    private var hasMore = true
    private var loading: ShopliveCancellable? = null
    private var generation = 0
    private val impressed = HashSet<String>()
    private val pendingImpressions = HashMap<String, Runnable>()

    private val listAdapter = CardAdapter()
    private val recycler = RecyclerView(context).apply { clipToPadding = false }
    private val refresh = SwipeRefreshLayout(context)
    private val spacing = object : RecyclerView.ItemDecoration() {
        override fun getItemOffsets(outRect: Rect, view: View, parent: RecyclerView, state: RecyclerView.State) {
            val h = dp(this@ShopliveCampaignListView.options.spacingDp) / 2
            outRect.set(h, h, h, h)
        }
    }

    init {
        recycler.adapter = listAdapter
        recycler.addItemDecoration(spacing)
        recycler.addOnScrollListener(object : RecyclerView.OnScrollListener() {
            override fun onScrolled(rv: RecyclerView, dx: Int, dy: Int) {
                checkImpressions()
                val last = when (val lm = rv.layoutManager) {
                    is LinearLayoutManager -> lm.findLastVisibleItemPosition() // also GridLayoutManager
                    is StaggeredGridLayoutManager -> lm.findLastVisibleItemPositions(null).maxOrNull() ?: -1
                    else -> return
                }
                if (last >= data.size - 1 - this@ShopliveCampaignListView.options.prefetchThreshold) {
                    loadNextPage()
                }
            }
        })
        recycler.addOnLayoutChangeListener { _, _, _, _, _, _, _, _, _ -> checkImpressions() }
        refresh.setOnRefreshListener { reload() }
        refresh.addView(recycler, LayoutParams(-1, -1))
        addView(refresh, LayoutParams(-1, -1))
        applyOptions()
    }

    /** Finds the cards that are shown enough, and reports each one once. */
    private fun checkImpressions() {
        val handler = onImpression ?: return
        val visibleKeys = HashSet<String>()
        val rect = Rect()
        for (i in 0 until recycler.childCount) {
            val child = recycler.getChildAt(i)
            val position = recycler.getChildAdapterPosition(child)
            if (position == RecyclerView.NO_POSITION || position !in data.indices) continue
            val area = child.width.toLong() * child.height
            if (area <= 0 || !child.getLocalVisibleRect(rect)) continue
            if (rect.width().toLong() * rect.height() / area.toFloat() < options.impressionVisibleRatio) continue
            val item = data[position]
            val key = item.campaignKey
            visibleKeys.add(key)
            if (key in impressed || key in pendingImpressions) continue
            if (options.impressionDwellMillis <= 0) {
                impressed.add(key)
                handler(item, position)
            } else {
                val task = Runnable {
                    pendingImpressions.remove(key)
                    impressed.add(key)
                    handler(item, position)
                }
                pendingImpressions[key] = task
                postDelayed(task, options.impressionDwellMillis)
            }
        }
        // A card that left the screen before the dwell time is not an impression.
        val gone = pendingImpressions.keys.filter { it !in visibleKeys }
        for (key in gone) pendingImpressions.remove(key)?.let { removeCallbacks(it) }
    }

    private fun applyOptions() {
        val o = options
        setBackgroundColor(o.backgroundColor)
        val pad = (dp(o.contentPaddingDp) - dp(o.spacingDp) / 2).coerceAtLeast(0)
        recycler.setPadding(pad, pad, pad, pad)
        recycler.layoutManager = when (val l = o.layout) {
            is Layout.Grid -> GridLayoutManager(context, l.columns.coerceAtLeast(1))
            is Layout.Carousel -> LinearLayoutManager(context, LinearLayoutManager.HORIZONTAL, false)
            is Layout.Custom -> l.layoutManager(context)
        }
        refresh.isEnabled = o.isRefreshEnabled && o.layout is Layout.Grid
        listAdapter.notifyDataSetChanged()
    }

    /** Clears the list and loads the first page. */
    fun reload() {
        generation++
        pendingImpressions.values.forEach { removeCallbacks(it) }
        pendingImpressions.clear()
        impressed.clear()
        loading?.cancel()
        loading = null
        data.clear()
        nextPage = ShopliveCampaignListRequest.MIN_PAGE
        hasMore = true
        listAdapter.notifyDataSetChanged()
        loadNextPage()
    }

    private fun loadNextPage() {
        if (loading != null || !hasMore) return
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
                    refresh.isRefreshing = false
                    onLoadError?.invoke(error)
                }
            }
        })
    }

    private fun didLoad(response: ShopliveCampaignListResponse) {
        loading = null
        refresh.isRefreshing = false
        hasMore = response.hasMore
        if (hasMore) nextPage++
        val start = data.size
        data.addAll(response.campaigns)
        if (response.campaigns.isNotEmpty()) listAdapter.notifyItemRangeInserted(start, response.campaigns.size)
        onLoaded?.invoke(response.campaigns, hasMore)
    }

    override fun onDetachedFromWindow() {
        loading?.cancel()
        loading = null
        super.onDetachedFromWindow()
    }

    private fun dp(v: Int) = (v * resources.displayMetrics.density).toInt()

    private inner class CardAdapter : RecyclerView.Adapter<CardHolder>() {
        override fun getItemCount() = data.size

        override fun onCreateViewHolder(parent: ViewGroup, viewType: Int): CardHolder {
            val card = ShopliveCampaignCardView(parent.context, options.card)
            val width = when (val l = options.layout) {
                is Layout.Carousel -> dp(l.itemWidthDp)
                is Layout.Custom -> l.itemWidthDp?.let { dp(it) } ?: ViewGroup.LayoutParams.MATCH_PARENT
                else -> ViewGroup.LayoutParams.MATCH_PARENT
            }
            card.layoutParams = RecyclerView.LayoutParams(width, ViewGroup.LayoutParams.WRAP_CONTENT)
            val holder = CardHolder(card)
            card.setOnClickListener { holder.card.item?.let { onSelect?.invoke(it) } }
            card.onActionTapped = { onActionTapped?.invoke(it) }
            return holder
        }

        override fun onBindViewHolder(holder: CardHolder, position: Int) {
            if (holder.card.style != options.card) holder.card.style = options.card
            holder.card.configure(data[position])
            cardConfigurator?.invoke(holder.card, data[position], position)
        }

        override fun onViewRecycled(holder: CardHolder) = holder.card.recycle()
    }

    private class CardHolder(val card: ShopliveCampaignCardView) : RecyclerView.ViewHolder(card)
}
