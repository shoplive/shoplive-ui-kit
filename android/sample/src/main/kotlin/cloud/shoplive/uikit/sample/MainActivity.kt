package cloud.shoplive.uikit.sample

import android.content.Context
import android.os.Bundle
import android.view.View
import android.widget.Button
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import androidx.activity.OnBackPressedCallback
import androidx.appcompat.app.AppCompatActivity

/** One screen of the catalog. */
abstract class Screen(val title: String) {
    abstract fun createView(context: Context): View
    /** Fills the options panel with the current values. */
    open val hasOptions: Boolean get() = true
    open fun buildPanel(panel: OptionsPanel) = Unit
    open fun onPause() = Unit
    open fun onResume() = Unit
    open fun onDestroy() = Unit
}

class MainActivity : AppCompatActivity() {
    private val stack = ArrayDeque<Screen?>()
    private lateinit var root: FrameLayout
    private var current: Screen? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        root = FrameLayout(this)
        setContentView(root)
        androidx.core.view.ViewCompat.setOnApplyWindowInsetsListener(root) { v, insets ->
            val bars = insets.getInsets(androidx.core.view.WindowInsetsCompat.Type.systemBars())
            v.setPadding(bars.left, bars.top, bars.right, bars.bottom)
            insets
        }
        val hasKey = Sample.initializeSdk(this)
        open(null)
        if (!hasKey) open(SettingsScreen { recreateCatalog() })
        onBackPressedDispatcher.addCallback(this, object : OnBackPressedCallback(true) {
            override fun handleOnBackPressed() {
                if (stack.size > 1) back() else finish()
            }
        })
    }

    private fun recreateCatalog() = Unit

    /** Opens a screen. `null` is the catalog home. */
    fun open(screen: Screen?) {
        current?.onPause()
        stack.addLast(screen)
        render(screen)
    }

    private fun back() {
        current?.onDestroy()
        stack.removeLast()
        render(stack.last())
        current?.onResume()
    }

    private fun render(screen: Screen?) {
        root.removeAllViews()
        current = screen
        val column = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        val bar = LinearLayout(this).apply {
            gravity = android.view.Gravity.CENTER_VERTICAL
            setBackgroundColor(0xFFEFEFEF.toInt())
            setPadding(dp(8), dp(8), dp(8), dp(8))
        }
        if (screen != null) bar.addView(Button(this).apply { text = "Back"; setOnClickListener { back() } })
        bar.addView(TextView(this).apply {
            text = screen?.title ?: "Shoplive UI Kit"
            textSize = 18f
            setTypeface(typeface, android.graphics.Typeface.BOLD)
            setPadding(dp(8), 0, 0, 0)
        }, LinearLayout.LayoutParams(0, -2, 1f))
        if (screen == null) {
            bar.addView(Button(this).apply { text = "Settings"; setOnClickListener { open(SettingsScreen { }) } })
        }
        column.addView(bar, LinearLayout.LayoutParams(-1, -2))

        val content = FrameLayout(this)
        column.addView(content, LinearLayout.LayoutParams(-1, 0, 1f))
        if (screen == null) {
            content.addView(catalogView())
        } else {
            content.addView(screen.createView(this))
            if (!screen.hasOptions) { root.addView(column); return }
            val panel = OptionsPanel(this).also { screen.buildPanel(it) }
            val panelHolder = FrameLayout(this).apply { addView(panel); visibility = View.GONE }
            column.addView(panelHolder, LinearLayout.LayoutParams(-1, (resources.displayMetrics.heightPixels * 0.42).toInt()))
            bar.addView(Button(this).apply {
                text = "Options"
                setOnClickListener {
                    panelHolder.visibility = if (panelHolder.visibility == View.GONE) View.VISIBLE else View.GONE
                }
            })
        }
        root.addView(column)
    }

    private fun catalogView(): View {
        val rows = listOf(
            Triple("Feed view", "Paging feed. Direction, infinite, prefetch, playback") { FeedScreen() as Screen },
            Triple("Campaign list", "Grid, list, carousel, upcoming, custom layout") { ListScreen() as Screen },
            Triple("Campaign card", "One card. Every style option") { CardScreen() as Screen },
            Triple("Preview player", "Muted preview of a campaign") { PreviewScreen() as Screen },
            Triple("Floating player", "In-app picture-in-picture") { FloatingScreen() as Screen },
        )
        val list = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL; setPadding(dp(16), dp(8), dp(16), dp(8)) }
        rows.forEach { (name, desc, make) ->
            list.addView(LinearLayout(this).apply {
                orientation = LinearLayout.VERTICAL
                setPadding(dp(8), dp(14), dp(8), dp(14))
                addView(TextView(context).apply { text = name; textSize = 17f })
                addView(TextView(context).apply { text = desc; textSize = 13f; setTextColor(0xFF777777.toInt()) })
                setOnClickListener { open(make()) }
            })
        }
        return android.widget.ScrollView(this).apply { addView(list) }
    }

    override fun onResume() { super.onResume(); current?.onResume() }
    override fun onPause() { current?.onPause(); super.onPause() }

    override fun onDestroy() {
        current?.onDestroy()
        super.onDestroy()
    }

    private fun dp(v: Int) = (v * resources.displayMetrics.density).toInt()
}
