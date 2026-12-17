package com.geekyants.device_shield.protection

import android.app.Activity
import android.os.Build

/** Stops other apps' windows from receiving or hijacking taps meant for the app. */
object OverlayProtection {
    internal fun canHideOverlays(sdkInt: Int): Boolean = sdkInt >= Build.VERSION_CODES.S

    /**
     * Drops touches that pass through another app's window (all versions) and,
     * on Android 12+, hides other apps' overlay windows while ours is visible.
     * Returns false if the platform refused either change.
     */
    fun apply(activity: Activity, enabled: Boolean): Boolean {
        // On the decor view, the filter covers every view in the window:
        // a ViewGroup that filters a touch never dispatches it to children.
        activity.window.decorView.filterTouchesWhenObscured = enabled
        if (!canHideOverlays(Build.VERSION.SDK_INT)) return true
        return try {
            activity.window.setHideOverlayWindows(enabled)
            true
        } catch (ignored: SecurityException) {
            // HIDE_OVERLAY_WINDOWS is in the plugin manifest; a host app can
            // still remove it with tools:node="remove".
            false
        }
    }
}
