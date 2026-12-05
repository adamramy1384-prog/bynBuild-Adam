package com.focuscoach.focuscoach

import android.app.Activity
import android.content.Intent
import android.graphics.Color
import android.os.Bundle
import android.view.Gravity
import android.view.View
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView

class BlockActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val pkg = intent.getStringExtra("pkg") ?: ""
        val prayer = intent.getStringExtra("prayer")
        val left = intent.getIntExtra("left", 0)
        val name = try {
            packageManager.getApplicationLabel(packageManager.getApplicationInfo(pkg, 0)).toString()
        } catch (e: Exception) { "التطبيق ده" }
        val pad = (24 * resources.displayMetrics.density).toInt()

        fun tv(t: String, size: Float, color: Int) = TextView(this).apply {
            text = t
            textSize = size
            setTextColor(color)
            gravity = Gravity.CENTER
            setPadding(0, pad / 2, 0, pad / 2)
        }

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setBackgroundColor(0xFF0F172A.toInt())
            setPadding(pad, pad, pad, pad)
            layoutDirection = View.LAYOUT_DIRECTION_RTL
        }
        if (prayer != null) {
            root.addView(tv("🕌", 64f, Color.WHITE))
            root.addView(tv("وقت صلاة $prayer", 24f, Color.WHITE))
            root.addView(tv("$name متعطل لمدة $left دقيقة تقريبًا. قوم صلّي وارتاح من الشاشة.", 16f, 0xFFCBD5E1.toInt()))
        } else {
            root.addView(tv("🔒", 64f, Color.WHITE))
            root.addView(tv("$name مقفول دلوقتي", 24f, Color.WHITE))
            root.addView(tv("إنت في جلسة تركيز. كمّل اللي بتعمله.", 16f, 0xFFCBD5E1.toInt()))
            root.addView(tv("محاولات النهاردة: ${Store.todayCount(this)}", 14f, 0xFF5EEAD4.toInt()))
        }
        root.addView(Button(this).apply {
            text = "رجوع للرئيسية"
            setOnClickListener { goHome() }
        })
        setContentView(root)
    }

    private fun goHome() {
        startActivity(
            Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        )
        finish()
    }
}
