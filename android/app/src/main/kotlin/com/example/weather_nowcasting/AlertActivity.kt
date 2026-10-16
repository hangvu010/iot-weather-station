package com.example.weather_nowcasting

import android.app.Activity
import android.graphics.Color
import android.os.Build
import android.os.Bundle
import android.view.Gravity
import android.view.WindowManager
import android.widget.LinearLayout
import android.widget.TextView

class AlertActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= 27) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        }
        window.addFlags(
            WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON or
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON,
        )
        val title = intent.getStringExtra("title") ?: "Trạm thời tiết"
        val body = intent.getStringExtra("body") ?: ""
        val layout = LinearLayout(this)
        layout.orientation = LinearLayout.VERTICAL
        layout.setPadding(48, 96, 48, 48)
        layout.setBackgroundColor(Color.parseColor("#F4F7FB"))
        layout.gravity = Gravity.CENTER_VERTICAL
        val titleView = TextView(this)
        titleView.text = title
        titleView.textSize = 28f
        titleView.setTextColor(Color.parseColor("#0F172A"))
        val bodyView = TextView(this)
        bodyView.text = body
        bodyView.textSize = 18f
        bodyView.setTextColor(Color.parseColor("#334155"))
        bodyView.setPadding(0, 24, 0, 0)
        layout.addView(titleView)
        layout.addView(bodyView)
        setContentView(layout)
    }
}
