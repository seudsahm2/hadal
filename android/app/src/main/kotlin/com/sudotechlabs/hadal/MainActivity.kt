package com.sudotechlabs.hadal

import android.content.Context
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var raceLink: WifiManager.WifiLock? = null
    private var heat: MethodChannel? = null
    private var stopHeat: (() -> Unit)? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hadal/race_link")
            .setMethodCallHandler { call, result ->
                if (call.method == "hold") {
                    result.success(holdRaceLink(call.arguments == true))
                } else {
                    result.notImplemented()
                }
            }
        heat = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hadal/heat").apply {
            setMethodCallHandler { call, result ->
                if (call.method == "watch") {
                    watchHeat()
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
        }
    }

    /** Android reports the present state at once, and then every change. */
    private fun watchHeat() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q || stopHeat != null) return
        val power = getSystemService(Context.POWER_SERVICE) as PowerManager
        val listener = PowerManager.OnThermalStatusChangedListener { heat?.invokeMethod("status", it) }
        power.addThermalStatusListener(mainExecutor, listener)
        stopHeat = { power.removeThermalStatusListener(listener) }
    }

    /**
     * Wi-Fi power saving can hold race packets back for a second. Android
     * applies this mode only while the app is visible and the screen is on.
     */
    private fun holdRaceLink(on: Boolean): Boolean {
        return try {
            if (on && raceLink == null) {
                val wifi = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
                @Suppress("DEPRECATION")
                val mode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    WifiManager.WIFI_MODE_FULL_LOW_LATENCY
                } else {
                    WifiManager.WIFI_MODE_FULL_HIGH_PERF
                }
                raceLink = wifi.createWifiLock(mode, "hadal:race").apply { setReferenceCounted(false) }
            }
            if (on) raceLink?.acquire() else raceLink?.release()
            raceLink?.isHeld == true
        } catch (_: Exception) {
            false
        }
    }

    override fun onDestroy() {
        holdRaceLink(false)
        stopHeat?.invoke()
        stopHeat = null
        heat = null
        super.onDestroy()
    }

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
