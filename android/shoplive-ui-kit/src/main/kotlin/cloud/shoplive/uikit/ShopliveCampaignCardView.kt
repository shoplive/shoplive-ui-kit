package cloud.shoplive.uikit

import android.content.Context
import android.graphics.Color
import android.graphics.Outline
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.view.View
import android.view.ViewGroup
import android.view.ViewOutlineProvider
import android.widget.Button
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import cloud.shoplive.player.ShopliveCampaignLifecycleStatus
import cloud.shoplive.player.ShopliveCampaignListItem
import cloud.shoplive.uikit.internal.ShopliveImageLoader
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.concurrent.Future

/** A card for one campaign: poster, status badge, title, metrics, schedule and an optional action button. */
class ShopliveCampaignCardView @JvmOverloads constructor(
    context: Context,
    style: Style = Style(),
) : LinearLayout(context) {

    data class Style(
        // Poster
        /** Poster width divided by height. */
        val posterAspectRatio: Float = 9f / 16f,
        val cornerRadiusDp: Float = 12f,
        val placeholderColor: Int = 0xFFE6E6E6.toInt(),

        // Visibility
        val showsStatusBadge: Boolean = true,
        val showsTitle: Boolean = true,
        val showsDescription: Boolean = false,
        val showsMetrics: Boolean = true,
        val showsSchedule: Boolean = false,
        /** Title of the action button. `null` hides the button. */
        val actionTitle: String? = null,

        // Fonts and colors
        val titleSizeSp: Float = 14f,
        val titleColor: Int = 0xFF111111.toInt(),
        val subtitleSizeSp: Float = 12f,
        val subtitleColor: Int = 0xFF777777.toInt(),
        val badgeSizeSp: Float = 11f,
        val liveColor: Int = 0xFFFF333F.toInt(),
        val upcomingColor: Int = 0xFF3366FF.toInt(),
        val closedColor: Int = 0xFF595959.toInt(),

        // Text. Replace them to localize.
        val liveText: String = "LIVE",
        val upcomingText: String = "예정",
        val closedText: String = "종료",
        val replayText: String = "다시보기",
        /** Called with the viewer count and the like count. */
        val metricsText: (viewers: Long?, likes: Long?) -> String = { viewers, likes ->
            listOfNotNull(viewers?.let { "시청 $it" }, likes?.let { "좋아요 $it" }).joinToString(" · ")
        },
        val dateFormat: String = "M월 d일 a h:mm",
    )

    var style: Style = style
        set(value) {
            field = value
            applyStyle()
            item?.let { configure(it) }
        }

    /** Called when the action button is tapped. */
    var onActionTapped: ((ShopliveCampaignListItem) -> Unit)? = null

    var item: ShopliveCampaignListItem? = null
        private set

    private val poster = ImageView(context).apply { scaleType = ImageView.ScaleType.CENTER_CROP }
    private val badge = TextView(context).apply {
        setTextColor(Color.WHITE)
        typeface = Typeface.DEFAULT_BOLD
        val h = dp(6); val v = dp(2)
        setPadding(h, v, h, v)
    }
    private val title = TextView(context).apply { maxLines = 2; typeface = Typeface.DEFAULT_BOLD }
    private val description = TextView(context).apply { maxLines = 1 }
    private val metrics = TextView(context)
    private val schedule = TextView(context)
    private val action = Button(context)
    private var imageTask: Future<*>? = null

    private val posterBox = object : FrameLayout(context) {
        override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
            val w = MeasureSpec.getSize(widthMeasureSpec)
            val h = (w / this@ShopliveCampaignCardView.style.posterAspectRatio).toInt()
            super.onMeasure(widthMeasureSpec, MeasureSpec.makeMeasureSpec(h, MeasureSpec.EXACTLY))
        }
    }

    init {
        orientation = VERTICAL
        posterBox.addView(poster, FrameLayout.LayoutParams(-1, -1))
        posterBox.addView(badge, FrameLayout.LayoutParams(-2, -2).apply {
            setMargins(dp(8), dp(8), 0, 0)
        })
        posterBox.clipToOutline = true
        addView(posterBox, LayoutParams(-1, -2))
        val textLp = { LayoutParams(-1, -2).apply { topMargin = dp(2) } }
        addView(title, textLp().apply { topMargin = dp(8) })
        addView(description, textLp())
        addView(metrics, textLp())
        addView(schedule, textLp())
        addView(action, textLp())
        action.setOnClickListener { item?.let { onActionTapped?.invoke(it) } }
        applyStyle()
    }

    private fun applyStyle() {
        val s = style
        posterBox.outlineProvider = object : ViewOutlineProvider() {
            override fun getOutline(view: View, outline: Outline) {
                outline.setRoundRect(0, 0, view.width, view.height, dp(s.cornerRadiusDp))
            }
        }
        posterBox.setBackgroundColor(s.placeholderColor)
        badge.setTextSize(android.util.TypedValue.COMPLEX_UNIT_SP, s.badgeSizeSp)
        title.setTextSize(android.util.TypedValue.COMPLEX_UNIT_SP, s.titleSizeSp)
        title.setTextColor(s.titleColor)
        listOf(description, metrics, schedule).forEach {
            it.setTextSize(android.util.TypedValue.COMPLEX_UNIT_SP, s.subtitleSizeSp)
            it.setTextColor(s.subtitleColor)
        }
        title.visibility = if (s.showsTitle) VISIBLE else GONE
        description.visibility = if (s.showsDescription) VISIBLE else GONE
        schedule.visibility = if (s.showsSchedule) VISIBLE else GONE
        action.visibility = if (s.actionTitle != null) VISIBLE else GONE
        action.text = s.actionTitle
    }

    /** Shows a campaign. */
    fun configure(item: ShopliveCampaignListItem) {
        this.item = item
        title.text = item.title
        description.text = item.description
        schedule.text = item.scheduledAt?.let {
            SimpleDateFormat(style.dateFormat, Locale.getDefault()).format(Date(toMillis(it)))
        }
        val m = item.metrics
        val viewers = if (m?.showUserCount == true) m.userCount else null
        val text = style.metricsText(viewers, m?.adoreCount)
        metrics.text = text
        metrics.visibility = if (style.showsMetrics && text.isNotEmpty()) VISIBLE else GONE

        val (label, color) = when (item.lifecycle.status) {
            is ShopliveCampaignLifecycleStatus.OnAir -> style.liveText to style.liveColor
            is ShopliveCampaignLifecycleStatus.Closed ->
                (if (item.archiveStream) style.replayText else style.closedText) to style.closedColor
            else -> style.upcomingText to style.upcomingColor
        }
        badge.text = label
        badge.background = GradientDrawable().apply {
            setColor(color)
            cornerRadius = dp(4f)
        }
        badge.visibility = if (style.showsStatusBadge) VISIBLE else GONE

        imageTask?.cancel(true)
        poster.setImageDrawable(null)
        val requested = item
        // A result can arrive after the card is reused. Apply it only to the same campaign.
        imageTask = ShopliveImageLoader.load(item.posterUrl) { bitmap ->
            if (this.item === requested) poster.setImageBitmap(bitmap)
        }
    }

    /** Resets the card for reuse. */
    fun recycle() {
        imageTask?.cancel(true)
        imageTask = null
        poster.setImageDrawable(null)
        item = null
    }

    override fun onDetachedFromWindow() {
        imageTask?.cancel(true)
        super.onDetachedFromWindow()
    }

    // The SDK gives a Long. Values below 10^10 are seconds, the others are milliseconds.
    private fun toMillis(value: Long) = if (value < 10_000_000_000L) value * 1000 else value

    private fun dp(v: Int) = (v * resources.displayMetrics.density).toInt()
    private fun dp(v: Float) = v * resources.displayMetrics.density
}
