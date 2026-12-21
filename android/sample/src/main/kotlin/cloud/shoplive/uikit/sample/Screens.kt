package cloud.shoplive.uikit.sample

import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.net.Uri
import android.view.View
import android.widget.Button
import android.widget.EditText
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import androidx.recyclerview.widget.GridLayoutManager
import androidx.recyclerview.widget.StaggeredGridLayoutManager
import cloud.shoplive.player.ShopliveCampaignListItem
import cloud.shoplive.player.ShopliveCampaignListRequest.Order
import cloud.shoplive.player.ShopliveCampaignListRequest.Status
import cloud.shoplive.player.ShoplivePipPosition
import cloud.shoplive.player.ShoplivePlayerRequest
import cloud.shoplive.player.ShopliveResizeMode
import cloud.shoplive.uikit.ShopliveCampaignCardView
import cloud.shoplive.uikit.ShopliveCampaignListView
import cloud.shoplive.uikit.ShopliveCampaignPreviewView
import cloud.shoplive.uikit.ShopliveFeedDirection
import cloud.shoplive.uikit.ShopliveFeedScrollMode
import cloud.shoplive.uikit.ShopliveFeedView
import cloud.shoplive.uikit.ShopliveFloatingPlayer

private fun Context.dp(v: Int) = (v * resources.displayMetrics.density).toInt()

private fun statusLabel(context: Context) = TextView(context).apply {
    textSize = 12f
    setTextColor(Color.DKGRAY)
    setBackgroundColor(0x99FFFFFF.toInt())
    setPadding(context.dp(8), context.dp(2), context.dp(8), context.dp(2))
}

/** Adds one control for every [ShopliveCampaignCardView.Style] option. */
private fun addCardStyleRows(p: OptionsPanel, style: ShopliveCampaignCardView.Style, set: (ShopliveCampaignCardView.Style) -> Unit) {
    var s = style
    fun change(edit: (ShopliveCampaignCardView.Style) -> ShopliveCampaignCardView.Style) { s = edit(s); set(s) }
    p.section("Card — poster")
    p.addSlider("Aspect ratio (w/h)", 0.4f, 2.0f, s.posterAspectRatio, "%.2f") { v -> change { it.copy(posterAspectRatio = v) } }
    p.addSlider("Corner radius (dp)", 0f, 40f, s.cornerRadiusDp, "%.0f") { v -> change { it.copy(cornerRadiusDp = v) } }
    p.section("Card — visible parts")
    p.addSwitch("Status badge", s.showsStatusBadge) { v -> change { it.copy(showsStatusBadge = v) } }
    p.addSwitch("Title", s.showsTitle) { v -> change { it.copy(showsTitle = v) } }
    p.addSwitch("Description", s.showsDescription) { v -> change { it.copy(showsDescription = v) } }
    p.addSwitch("Metrics", s.showsMetrics) { v -> change { it.copy(showsMetrics = v) } }
    p.addSwitch("Schedule", s.showsSchedule) { v -> change { it.copy(showsSchedule = v) } }
    p.addSwitch("Action button", s.actionTitle != null) { v -> change { it.copy(actionTitle = if (v) "알림 받기" else null) } }
    p.section("Card — fonts and colors")
    p.addSlider("Title font size (sp)", 10f, 24f, s.titleSizeSp, "%.0f") { v -> change { it.copy(titleSizeSp = v) } }
    p.addSlider("Subtitle font size (sp)", 9f, 20f, s.subtitleSizeSp, "%.0f") { v -> change { it.copy(subtitleSizeSp = v) } }
    p.addSegment("Live badge color", listOf("Red", "Orange", "Purple"), 0) { i ->
        change { it.copy(liveColor = intArrayOf(0xFFFF333F.toInt(), 0xFFFF9500.toInt(), 0xFF8E44AD.toInt())[i]) }
    }
    p.addSegment("Texts", listOf("Korean", "English"), 0) { i ->
        change {
            if (i == 0) it.copy(liveText = "LIVE", upcomingText = "예정", closedText = "종료", replayText = "다시보기")
            else it.copy(liveText = "LIVE", upcomingText = "UPCOMING", closedText = "ENDED", replayText = "REPLAY")
        }
    }
}

class SettingsScreen(private val onSaved: () -> Unit) : Screen("Settings") {
    override val hasOptions = false
    override fun createView(context: Context): View {
        val field = EditText(context).apply {
            hint = "Shoplive access key"
            setSingleLine()
            setText(Sample.accessKey(context))
        }
        val status = TextView(context).apply {
            text = if (Sample.accessKey(context) == null) "Enter your access key, then go back."
            else "Access key is set. Restart the app after you change it."
        }
        return LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(context.dp(16), context.dp(16), context.dp(16), context.dp(16))
            addView(field)
            addView(Button(context).apply {
                text = "Save and initialize"
                setOnClickListener {
                    val key = field.text.toString()
                    if (key.isNotEmpty()) {
                        Sample.save(context, key)
                        Sample.initializeSdk(context)
                        status.text = "Saved. Restart the app so every screen uses the new key."
                        onSaved()
                    }
                }
            })
            addView(status)
        }
    }
}

class FeedScreen : Screen("Feed view") {
    private lateinit var feed: ShopliveFeedView
    private lateinit var status: TextView

    override fun createView(context: Context): View {
        feed = ShopliveFeedView(context)
        status = statusLabel(context)
        feed.onImpression = { index, page -> android.util.Log.d("ShopliveUIKit", "[impression] feed page $index ${page.campaignKey}") }
        feed.onPageChanged = { index, page -> status.text = "page $index · ${page.campaignKey}" }
        feed.onLoadError = { status.text = "load error: ${it.code} ${it.message}" }
        feed.onReachedEnd = { status.text = "reached end (isInfinite = false)" }
        feed.onPlayerRequest = { _, request ->
            if (request is ShoplivePlayerRequest.Navigation) {
                context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(request.url)))
            }
        }
        feed.reload()
        return FrameLayout(context).apply {
            addView(feed, FrameLayout.LayoutParams(-1, -1))
            addView(status, FrameLayout.LayoutParams(-1, -2))
        }
    }

    override fun onPause() = feed.stopAll()
    override fun onResume() { if (this::feed.isInitialized) feed.resume() }
    override fun onDestroy() = feed.stopAll()

    override fun buildPanel(panel: OptionsPanel) {
        val o = feed.options
        fun set(edit: (ShopliveFeedView.Options) -> ShopliveFeedView.Options) { feed.options = edit(feed.options) }
        panel.section("Layout")
        panel.addSegment("Direction", listOf("Vertical", "Horizontal"), if (o.direction == ShopliveFeedDirection.VERTICAL) 0 else 1) {
            set { o -> o.copy(direction = if (it == 0) ShopliveFeedDirection.VERTICAL else ShopliveFeedDirection.HORIZONTAL) }
        }
        panel.addSegment("Scroll mode", listOf("Paging", "Momentum"), if (o.scrollMode == ShopliveFeedScrollMode.PAGING) 0 else 1) {
            set { o -> o.copy(scrollMode = if (it == 0) ShopliveFeedScrollMode.PAGING else ShopliveFeedScrollMode.MOMENTUM) }
        }
        panel.addSwitch("Scroll enabled", o.isScrollEnabled) { v -> set { it.copy(isScrollEnabled = v) } }
        panel.addSegment("Background", listOf("Black", "Gray", "White"), 0) {
            set { o -> o.copy(backgroundColor = intArrayOf(Color.BLACK, Color.DKGRAY, Color.WHITE)[it]) }
        }
        panel.section("Loading")
        panel.addSwitch("Infinite (loop at the end)", o.isInfinite) { v -> set { it.copy(isInfinite = v) } }
        panel.addStepper("Prefetch threshold", 0, 10, o.prefetchThreshold) { v -> set { it.copy(prefetchThreshold = v) } }
        panel.addStepper("Warm pages (muted, ahead)", 0, 3, o.warmPages) { v -> set { it.copy(warmPages = v) } }
        panel.addStepper("Page size (reload)", 1, 30, o.pageSize) { v -> set { it.copy(pageSize = v) }; feed.reload() }
        panel.addSegment("Order (reload)", listOf("Descending", "Ascending"), if (o.order == Order.DESCENDING) 0 else 1) {
            set { o -> o.copy(order = if (it == 0) Order.DESCENDING else Order.ASCENDING) }; feed.reload()
        }
        listOf("On air" to Status.ONAIR, "Closed" to Status.CLOSED, "Ready" to Status.READY).forEach { (name, st) ->
            panel.addSwitch("Status: $name (reload)", st in o.statuses) { on ->
                set { it.copy(statuses = it.statuses.filter { s -> s != st } + if (on) listOf(st) else emptyList()) }
                feed.reload()
            }
        }
        panel.addText("Own campaign keys (comma separated)", "key1,key2") { text ->
            val keys = text.split(",").map { it.trim() }.filter { it.isNotEmpty() }
            set { it.copy(campaignKeys = keys.ifEmpty { null }) }
            feed.reload()
        }
        panel.section("Playback")
        panel.addSwitch("Auto play", o.autoPlay) { v -> set { it.copy(autoPlay = v) } }
        panel.addSwitch("Muted", feed.isMuted) { feed.isMuted = it }
        panel.section("Actions")
        panel.addButtons(listOf("Reload" to { feed.reload() }, "Stop all" to { feed.stopAll() }, "Resume" to { feed.resume() }))
        panel.addButtons(listOf("Go to first" to { feed.scrollTo(0) }, "Go to next" to { feed.scrollTo(feed.currentIndex + 1) }))
    }
}

class ListScreen : Screen("Campaign list") {
    private enum class Mode { GRID, LIST, CAROUSEL, UPCOMING, CUSTOM }
    private var mode = Mode.GRID
    private var columns = 2
    private var itemWidth = 140
    private lateinit var list: ShopliveCampaignListView
    private lateinit var status: TextView

    override fun createView(context: Context): View {
        list = ShopliveCampaignListView(context)
        status = statusLabel(context)
        list.onSelect = { status.text = "selected ${it.campaignKey}" }
        list.onActionTapped = { status.text = "action: ${it.title ?: it.campaignKey}" }
        list.onLoadError = { status.text = "load error: ${it.code} ${it.message}" }
        list.onLoaded = { items, more -> status.text = "loaded ${items.size}, hasMore=$more" }
        applyMode()
        return FrameLayout(context).apply {
            addView(list, FrameLayout.LayoutParams(-1, -1))
            addView(status, FrameLayout.LayoutParams(-1, -2, android.view.Gravity.BOTTOM))
        }
    }

    private fun applyMode() {
        var o = list.options
        o = when (mode) {
            Mode.GRID -> o.copy(layout = ShopliveCampaignListView.Layout.Grid(columns))
            Mode.LIST -> o.copy(layout = ShopliveCampaignListView.Layout.Grid(1))
            Mode.CAROUSEL -> o.copy(layout = ShopliveCampaignListView.Layout.Carousel(itemWidth))
            Mode.UPCOMING -> ShopliveCampaignListView.Options.upcoming("알림 받기").let {
                it.copy(card = o.card.copy(showsSchedule = true, actionTitle = o.card.actionTitle ?: "알림 받기"))
            }
            Mode.CUSTOM -> o.copy(layout = ShopliveCampaignListView.Layout.Custom { _ ->
                StaggeredGridLayoutManager(2, StaggeredGridLayoutManager.VERTICAL)
            })
        }
        if (mode != Mode.UPCOMING) o = o.copy(statuses = list.options.statuses, order = list.options.order)
        list.options = o
        list.reload()
    }

    override fun buildPanel(panel: OptionsPanel) {
        val o = list.options
        fun set(edit: (ShopliveCampaignListView.Options) -> ShopliveCampaignListView.Options) { list.options = edit(list.options) }
        panel.section("Layout")
        panel.addSegment("Preset", listOf("Grid", "List", "Carousel", "Upcoming", "Custom"), mode.ordinal) {
            mode = Mode.values()[it]; applyMode()
        }
        panel.addStepper("Grid columns", 1, 4, columns) { columns = it; if (mode == Mode.GRID) applyMode() }
        panel.addSlider("Carousel item width (dp)", 80f, 260f, itemWidth.toFloat(), "%.0f") {
            itemWidth = it.toInt(); if (mode == Mode.CAROUSEL) applyMode()
        }
        panel.addSlider("Spacing (dp)", 0f, 32f, o.spacingDp.toFloat(), "%.0f") { v -> set { it.copy(spacingDp = v.toInt()) } }
        panel.addSlider("Content padding (dp)", 0f, 40f, o.contentPaddingDp.toFloat(), "%.0f") { v -> set { it.copy(contentPaddingDp = v.toInt()) } }
        panel.addSwitch("Pull to refresh", o.isRefreshEnabled) { v -> set { it.copy(isRefreshEnabled = v) } }
        panel.addSegment("Background", listOf("White", "Gray", "Black"), 0) {
            set { o -> o.copy(backgroundColor = intArrayOf(Color.WHITE, 0xFFE0E0E0.toInt(), Color.BLACK)[it]) }
        }
        panel.section("Loading")
        panel.addStepper("Page size (reload)", 1, 40, o.pageSize) { v -> set { it.copy(pageSize = v) }; list.reload() }
        panel.addStepper("Prefetch threshold", 0, 10, o.prefetchThreshold) { v -> set { it.copy(prefetchThreshold = v) } }
        panel.addSegment("Order (reload)", listOf("Descending", "Ascending"), if (o.order == Order.DESCENDING) 0 else 1) {
            set { o -> o.copy(order = if (it == 0) Order.DESCENDING else Order.ASCENDING) }; list.reload()
        }
        listOf("On air" to Status.ONAIR, "Closed" to Status.CLOSED, "Ready" to Status.READY).forEach { (name, st) ->
            panel.addSwitch("Status: $name (reload)", st in o.statuses) { on ->
                set { it.copy(statuses = it.statuses.filter { s -> s != st } + if (on) listOf(st) else emptyList()) }
                list.reload()
            }
        }
        addCardStyleRows(panel, o.card) { s -> set { it.copy(card = s) } }
        panel.section("Actions")
        panel.addButtons(listOf("Reload" to { list.reload() }))
    }
}

class CardScreen : Screen("Campaign card") {
    private lateinit var card: ShopliveCampaignCardView
    private lateinit var status: TextView
    private var items: List<ShopliveCampaignListItem> = emptyList()
    private var index = 0
    private var widthDp = 220

    override fun createView(context: Context): View {
        card = ShopliveCampaignCardView(context)
        status = statusLabel(context)
        card.onActionTapped = { status.text = "action: ${it.campaignKey}" }
        Sample.loadCampaigns { list, error ->
            card.post {
                if (list != null) { items = list; show(0); status.text = "${list.size} campaigns loaded" }
                else status.text = "load error: ${error?.code} ${error?.message}"
            }
        }
        return FrameLayout(context).apply {
            addView(card, FrameLayout.LayoutParams(context.dp(widthDp), -2, android.view.Gravity.CENTER_HORIZONTAL).apply { topMargin = context.dp(16) })
            addView(status, FrameLayout.LayoutParams(-1, -2, android.view.Gravity.BOTTOM))
        }
    }

    private fun show(i: Int) {
        if (items.isEmpty()) return
        index = i.coerceIn(0, items.size - 1)
        card.configure(items[index])
    }

    override fun buildPanel(panel: OptionsPanel) {
        panel.section("Sample")
        panel.addStepper("Campaign index", 0, (items.size - 1).coerceAtLeast(0), index) { show(it) }
        panel.addSlider("Card width (dp)", 120f, 360f, widthDp.toFloat(), "%.0f") {
            widthDp = it.toInt()
            card.layoutParams = (card.layoutParams as FrameLayout.LayoutParams).apply { width = card.context.dp(widthDp) }
        }
        addCardStyleRows(panel, card.style) { card.style = it }
    }
}

class PreviewScreen : Screen("Preview player") {
    private lateinit var preview: ShopliveCampaignPreviewView
    private lateinit var status: TextView
    private var keys: List<String> = emptyList()
    private var index = 0

    override fun createView(context: Context): View {
        preview = ShopliveCampaignPreviewView(context)
        status = statusLabel(context)
        preview.onPlayerEvent = { status.text = "event: $it" }
        Sample.loadCampaigns { list, error ->
            preview.post {
                if (list != null) { keys = list.map { it.campaignKey }; status.text = "${list.size} campaigns loaded. Open Options and press Play." }
                else status.text = "load error: ${error?.code} ${error?.message}"
            }
        }
        return FrameLayout(context).apply {
            addView(preview, FrameLayout.LayoutParams(context.dp(200), context.dp(356), android.view.Gravity.CENTER_HORIZONTAL).apply { topMargin = context.dp(16) })
            addView(status, FrameLayout.LayoutParams(-1, -2, android.view.Gravity.BOTTOM))
        }
    }

    override fun onDestroy() = preview.stop()

    override fun buildPanel(panel: OptionsPanel) {
        val o = preview.options
        fun set(edit: (ShopliveCampaignPreviewView.Options) -> ShopliveCampaignPreviewView.Options) { preview.options = edit(preview.options) }
        fun resize(w: Int? = null, h: Int? = null) {
            preview.layoutParams = (preview.layoutParams as FrameLayout.LayoutParams).apply {
                w?.let { width = preview.context.dp(it) }; h?.let { height = preview.context.dp(it) }
            }
        }
        panel.section("Sample")
        panel.addStepper("Campaign index", 0, (keys.size - 1).coerceAtLeast(0), index) { index = it }
        panel.addSlider("Width (dp)", 120f, 360f, 200f, "%.0f") { resize(w = it.toInt()) }
        panel.addSlider("Height (dp)", 120f, 600f, 356f, "%.0f") { resize(h = it.toInt()) }
        panel.section("Options")
        panel.addSlider("Corner radius (dp)", 0f, 60f, o.cornerRadiusDp, "%.0f") { v -> set { it.copy(cornerRadiusDp = v) } }
        panel.addSwitch("Muted", o.isMuted) { v -> set { it.copy(isMuted = v) } }
        panel.addSegment("Resize mode", listOf("Default", "Fill", "Fit"), 1) {
            set { o -> o.copy(resizeMode = listOf(ShopliveResizeMode.DEFAULT, ShopliveResizeMode.FILL, ShopliveResizeMode.FIT)[it]) }
        }
        panel.addSegment("Background", listOf("Black", "Gray", "White"), 0) {
            set { o -> o.copy(backgroundColor = intArrayOf(Color.BLACK, Color.DKGRAY, Color.WHITE)[it]) }
        }
        panel.section("Actions")
        panel.addButtons(listOf(
            "Play" to { keys.getOrNull(index)?.let { preview.stop(); preview.play(it) } },
            "Stop" to { preview.stop() },
        ))
    }
}

class FloatingScreen : Screen("Floating player") {
    private lateinit var floating: ShopliveFloatingPlayer
    private lateinit var status: TextView
    private var keys: List<String> = emptyList()
    private var index = 0
    private var vertical = 2
    private var horizontal = 2

    override fun createView(context: Context): View {
        floating = ShopliveFloatingPlayer(context)
        status = statusLabel(context)
        floating.onPlayerEvent = { status.text = "event: $it" }
        Sample.loadCampaigns { list, error ->
            status.post {
                if (list != null) { keys = list.map { it.campaignKey }; status.text = "${list.size} campaigns loaded. Open Options and press Present." }
                else status.text = "load error: ${error?.code} ${error?.message}"
            }
        }
        return FrameLayout(context).apply { addView(status, FrameLayout.LayoutParams(-1, -2)) }
    }

    private fun position() = listOf(
        listOf(ShoplivePipPosition.TOP_LEFT, ShoplivePipPosition.TOP_CENTER, ShoplivePipPosition.TOP_RIGHT),
        listOf(ShoplivePipPosition.MIDDLE_LEFT, ShoplivePipPosition.MIDDLE_CENTER, ShoplivePipPosition.MIDDLE_RIGHT),
        listOf(ShoplivePipPosition.BOTTOM_LEFT, ShoplivePipPosition.BOTTOM_CENTER, ShoplivePipPosition.BOTTOM_RIGHT),
    )[vertical][horizontal]

    override fun buildPanel(panel: OptionsPanel) {
        val o = floating.options
        fun set(edit: (ShopliveFloatingPlayer.Options) -> ShopliveFloatingPlayer.Options) { floating.options = edit(floating.options) }
        panel.section("Sample")
        panel.addStepper("Campaign index", 0, (keys.size - 1).coerceAtLeast(0), index) { index = it }
        panel.section("Options (applied at the next Present)")
        panel.addSegment("Vertical position", listOf("Top", "Middle", "Bottom"), vertical) { vertical = it; set { o -> o.copy(position = position()) } }
        panel.addSegment("Horizontal position", listOf("Left", "Center", "Right"), horizontal) { horizontal = it; set { o -> o.copy(position = position()) } }
        panel.addSlider("Scale", 0.1f, 0.8f, o.scale, "%.2f") { v -> set { it.copy(scale = v) } }
        panel.addSwitch("Drag out to close", o.isDragOutToCloseEnabled) { v -> set { it.copy(isDragOutToCloseEnabled = v) } }
        panel.addSwitch("Muted", o.isMuted) { v -> set { it.copy(isMuted = v) } }
        panel.section("Actions")
        panel.addButtons(listOf(
            "Present" to { keys.getOrNull(index)?.let { floating.present(it) } },
            "Close" to { floating.close() },
        ))
    }
}
