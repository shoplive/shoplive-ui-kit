package cloud.shoplive.uikit.sample

import android.content.Context
import android.text.InputType
import android.view.View
import android.widget.Button
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.RadioButton
import android.widget.RadioGroup
import android.widget.ScrollView
import android.widget.SeekBar
import android.widget.Switch
import android.widget.TextView

/** A scrolling form with controls (switch, slider, segmented, stepper) for one component. */
class OptionsPanel(private val context: Context) : ScrollView(context) {
    private val column = LinearLayout(context).apply {
        orientation = LinearLayout.VERTICAL
        val p = dp(16)
        setPadding(p, p, p, p)
    }

    init {
        setBackgroundColor(0xFFF7F7F7.toInt())
        addView(column)
    }

    private fun dp(v: Int) = (v * resources.displayMetrics.density).toInt()

    private fun add(view: View) {
        column.addView(view, LinearLayout.LayoutParams(-1, -2).apply { topMargin = dp(10) })
    }

    fun section(text: String) = add(TextView(context).apply {
        this.text = text.uppercase()
        textSize = 11f
        setTextColor(0xFF777777.toInt())
    })

    fun addSwitch(title: String, value: Boolean, onChange: (Boolean) -> Unit) = add(Switch(context).apply {
        text = title
        isChecked = value
        setOnCheckedChangeListener { _, on -> onChange(on) }
    })

    fun addSlider(title: String, min: Float, max: Float, value: Float, format: String = "%.1f", onChange: (Float) -> Unit) {
        val label = TextView(context)
        fun update(v: Float) { label.text = "$title: ${String.format(format, v)}" }
        update(value)
        val steps = 100
        val bar = SeekBar(context).apply {
            this.max = steps
            progress = (((value - min) / (max - min)) * steps).toInt().coerceIn(0, steps)
            setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
                override fun onProgressChanged(s: SeekBar, p: Int, fromUser: Boolean) {
                    if (!fromUser) return
                    val v = min + (max - min) * p / steps
                    update(v)
                    onChange(v)
                }
                override fun onStartTrackingTouch(s: SeekBar) = Unit
                override fun onStopTrackingTouch(s: SeekBar) = Unit
            })
        }
        add(LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            addView(label); addView(bar)
        })
    }

    fun addSegment(title: String, items: List<String>, selected: Int, onChange: (Int) -> Unit) {
        val group = RadioGroup(context).apply { orientation = RadioGroup.HORIZONTAL }
        items.forEachIndexed { i, name ->
            group.addView(RadioButton(context).apply { text = name; id = View.generateViewId(); tag = i })
        }
        (group.getChildAt(selected) as? RadioButton)?.isChecked = true
        group.setOnCheckedChangeListener { g, id -> onChange(g.findViewById<View>(id).tag as Int) }
        add(LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            addView(TextView(context).apply { text = title })
            addView(android.widget.HorizontalScrollView(context).apply { addView(group) })
        })
    }

    fun addStepper(title: String, min: Int, max: Int, value: Int, onChange: (Int) -> Unit) {
        var current = value
        val label = TextView(context).apply { text = "$title: $current" }
        fun step(d: Int) {
            current = (current + d).coerceIn(min, max)
            label.text = "$title: $current"
            onChange(current)
        }
        add(LinearLayout(context).apply {
            gravity = android.view.Gravity.CENTER_VERTICAL
            addView(label, LinearLayout.LayoutParams(0, -2, 1f))
            addView(Button(context).apply { text = "−"; setOnClickListener { step(-1) } })
            addView(Button(context).apply { text = "+"; setOnClickListener { step(1) } })
        })
    }

    fun addText(title: String, hint: String, onApply: (String) -> Unit) {
        val field = EditText(context).apply { this.hint = hint; inputType = InputType.TYPE_CLASS_TEXT; setSingleLine() }
        add(LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            addView(TextView(context).apply { text = title })
            addView(LinearLayout(context).apply {
                addView(field, LinearLayout.LayoutParams(0, -2, 1f))
                addView(Button(context).apply { text = "Apply"; setOnClickListener { onApply(field.text.toString()) } })
            })
        })
    }

    fun addButtons(items: List<Pair<String, () -> Unit>>) = add(LinearLayout(context).apply {
        items.forEach { (name, action) ->
            addView(Button(context).apply { text = name; setOnClickListener { action() } },
                LinearLayout.LayoutParams(0, -2, 1f))
        }
    })
}
