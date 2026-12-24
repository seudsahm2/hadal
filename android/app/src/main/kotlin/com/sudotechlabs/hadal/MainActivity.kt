package com.sudotechlabs.hadal

import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        val profiling = java.io.File(cacheDir, "shelf-profile.json").isFile
        super.onCreate(savedInstanceState)
        if (profiling) {
            window.addFlags(android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        }
        lockTo60Hz()
    }

    override fun onResume() {
        super.onResume()
        lockTo60Hz()
    }

    /**
     * The race is drawn by a CPU renderer with a fixed 60 Hz simulation.
     * On 90/120 Hz screens Flutter would otherwise render every vsync -
     * double the CPU/GPU work (and heat) for frames the sim never changes.
     * Pick the display mode closest to 60 Hz at the current resolution.
     */
    private fun lockTo60Hz() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return
        @Suppress("DEPRECATION")
        val display = windowManager.defaultDisplay ?: return
        val current = display.mode
        val best = display.supportedModes
            .filter { it.physicalWidth == current.physicalWidth && it.physicalHeight == current.physicalHeight }
            .filter { it.refreshRate >= 59f }
            .minByOrNull { it.refreshRate } ?: return
        val attrs = window.attributes
        if (attrs.preferredDisplayModeId != best.modeId) {
            attrs.preferredDisplayModeId = best.modeId
            window.attributes = attrs
        }
    }
}
