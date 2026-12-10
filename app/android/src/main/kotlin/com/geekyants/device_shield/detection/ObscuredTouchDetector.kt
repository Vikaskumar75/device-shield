package com.geekyants.device_shield.detection

import android.annotation.TargetApi
import android.app.Activity
import android.os.Build
import android.view.KeyboardShortcutGroup
import android.view.Menu
import android.view.MotionEvent
import android.view.Window

/**
 * Reports taps that reach the app through another app's window drawn on top,
 * the pattern tapjacking relies on. Android sets `FLAG_WINDOW_IS_OBSCURED`
 * on such touches; a window callback sees them before any view does, so this
 * works whether or not [com.geekyants.device_shield.protection.OverlayProtection]
 * then drops them.
 */
object ObscuredTouchDetector {
    internal fun isObscuredTap(action: Int, flags: Int): Boolean =
        action == MotionEvent.ACTION_DOWN && (flags and MotionEvent.FLAG_WINDOW_IS_OBSCURED) != 0

    fun start(activity: Activity, onObscuredTouch: () -> Unit) {
        val window = activity.window
        val current = window.callback ?: return
        if (current is ObservingCallback) return
        window.callback = ObservingCallback(current, onObscuredTouch)
    }

    fun stop(activity: Activity) {
        val window = activity.window
        val current = window.callback
        // If something wrapped our callback since, leave the chain alone.
        if (current is ObservingCallback) window.callback = current.inner
    }

    private class ObservingCallback(val inner: Window.Callback, private val onObscuredTouch: () -> Unit) :
        Window.Callback by inner {
        override fun dispatchTouchEvent(event: MotionEvent): Boolean {
            if (isObscuredTap(event.actionMasked, event.flags)) onObscuredTouch()
            return inner.dispatchTouchEvent(event)
        }

        // Kotlin's `by` doesn't forward Java default methods; without these
        // the activity would lose keyboard-shortcut and pointer-capture calls.
        @TargetApi(Build.VERSION_CODES.N)
        override fun onProvideKeyboardShortcuts(data: MutableList<KeyboardShortcutGroup>?, menu: Menu?, deviceId: Int) =
            inner.onProvideKeyboardShortcuts(data, menu, deviceId)

        @TargetApi(Build.VERSION_CODES.O)
        override fun onPointerCaptureChanged(hasCapture: Boolean) = inner.onPointerCaptureChanged(hasCapture)
    }
}
