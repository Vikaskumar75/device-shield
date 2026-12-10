package com.geekyants.device_shield.detection

import android.app.Activity
import android.os.Build
import android.view.WindowManager
import java.util.function.Consumer

/**
 * Whether the app's window is visible in a screen recording, from the
 * Android 15 (API 35) screen-recording callback. Older versions have no
 * reliable signal, so they report unsupported rather than "not recording".
 *
 * The callback only knows about recorders that use `MediaProjection`, such
 * as the system screen recorder and casting. `adb shell screenrecord` and
 * scrcpy aren't reported.
 */
object ScreenRecordingDetector {
    private var callback: Consumer<Int>? = null

    // Null while not observing: there's no activity, or registration failed.
    @Volatile private var isRecorded: Boolean? = null

    internal fun isSupported(sdkInt: Int): Boolean = sdkInt >= Build.VERSION_CODES.VANILLA_ICE_CREAM

    fun check(): Map<String, Any> = evaluate(isSupported(Build.VERSION.SDK_INT), isRecorded)

    internal fun evaluate(supported: Boolean, recorded: Boolean?): Map<String, Any> = when {
        !supported -> unsupported("Screen recording detection needs Android 15 or later.")
        recorded == null -> unsupported("No activity is attached yet.")
        else -> mapOf("supported" to true, "isCaptured" to recorded)
    }

    private fun unsupported(reason: String): Map<String, Any> =
        mapOf("supported" to false, "isCaptured" to false, "reason" to reason)

    /** Starts observing [activity]. [onChange] runs on the main thread when the state changes. */
    fun start(activity: Activity, onChange: (Boolean) -> Unit) {
        if (!isSupported(Build.VERSION.SDK_INT) || callback != null) return

        val newCallback = Consumer<Int> { state ->
            val recorded = state == WindowManager.SCREEN_RECORDING_STATE_VISIBLE
            if (recorded != isRecorded) {
                isRecorded = recorded
                onChange(recorded)
            }
        }
        try {
            val initial = activity.windowManager.addScreenRecordingCallback(activity.mainExecutor, newCallback)
            isRecorded = initial == WindowManager.SCREEN_RECORDING_STATE_VISIBLE
            callback = newCallback
        } catch (ignored: SecurityException) {
            // DETECT_SCREEN_RECORDING is in the plugin manifest; a host app
            // can still remove it. Stay unsupported rather than crash.
        }
    }

    fun stop(activity: Activity) {
        val existing = callback ?: return
        callback = null
        isRecorded = null
        try {
            activity.windowManager.removeScreenRecordingCallback(existing)
        } catch (ignored: SecurityException) {
        }
    }
}
