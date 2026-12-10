package com.geekyants.device_shield.protection

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PersistableBundle
import java.util.UUID

/**
 * Copies text marked as sensitive and removes it after a delay, but only if
 * it's still what's on the clipboard: something the user copied since is
 * left alone.
 */
object SensitiveClipboard {
    // ClipDescription.EXTRA_IS_SENSITIVE is public from Android 13, where the
    // system hides the clip's preview. Earlier versions ignore it, but some
    // keyboards read the same key.
    private const val EXTRA_IS_SENSITIVE = "android.content.extra.IS_SENSITIVE"
    private const val LABEL_PREFIX = "device_shield:"

    // Android 10+ hides the clipboard from apps in the background, so the
    // clip can't be checked there. Retry until the app is back in front, for
    // at most an hour; Android 13+ clears the clipboard itself by then.
    private const val RETRY_INTERVAL_MILLIS = 1_000L
    private const val MAX_RETRIES = 3_600

    private val handler by lazy { Handler(Looper.getMainLooper()) }
    private var pendingClear: Runnable? = null

    /** Must run on the main thread. Returns false if there's no clipboard. */
    fun copy(context: Context, text: String, clearAfterMillis: Long): Boolean {
        val clipboard = context.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager ?: return false
        // A label unique to this copy, so the delayed clear can tell whether
        // the clip is still ours.
        val label = LABEL_PREFIX + UUID.randomUUID()
        val clip = ClipData.newPlainText(label, text)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            clip.description.extras = PersistableBundle().apply { putBoolean(EXTRA_IS_SENSITIVE, true) }
        }
        clipboard.setPrimaryClip(clip)

        schedule(clearAfterMillis) { clearIfStillOurs(clipboard, label, retriesLeft = MAX_RETRIES) }
        return true
    }

    internal enum class Decision { CLEAR, LEAVE, RETRY }

    /** [currentLabel] is null when the clipboard can't be read or is empty. */
    internal fun decide(currentLabel: CharSequence?, ourLabel: String, retriesLeft: Int): Decision = when {
        currentLabel == null -> if (retriesLeft > 0) Decision.RETRY else Decision.LEAVE
        currentLabel.toString() == ourLabel -> Decision.CLEAR
        else -> Decision.LEAVE
    }

    private fun schedule(delayMillis: Long, action: () -> Unit) {
        pendingClear?.let(handler::removeCallbacks)
        pendingClear = Runnable(action).also { handler.postDelayed(it, delayMillis) }
    }

    private fun clearIfStillOurs(clipboard: ClipboardManager, label: String, retriesLeft: Int) {
        pendingClear = null
        when (decide(clipboard.primaryClipDescription?.label, label, retriesLeft)) {
            Decision.LEAVE -> return

            Decision.RETRY -> schedule(RETRY_INTERVAL_MILLIS) {
                clearIfStillOurs(clipboard, label, retriesLeft - 1)
            }

            Decision.CLEAR -> if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                clipboard.clearPrimaryClip()
            } else {
                clipboard.setPrimaryClip(ClipData.newPlainText("", ""))
            }
        }
    }
}
