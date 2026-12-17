package com.geekyants.device_shield.detection

import android.content.ContentResolver
import android.content.Context
import android.provider.Settings

/** Reports whether developer options, USB debugging or wireless debugging are on. */
object DeveloperOptionsDetector {
    // Settings.Global.ADB_WIFI_ENABLED is hidden from the SDK. Its value has
    // been stable since wireless debugging arrived in Android 11; on older
    // versions the setting doesn't exist and reads as off.
    private const val ADB_WIFI_ENABLED = "adb_wifi_enabled"

    fun check(context: Context): Map<String, Any> {
        val resolver = context.contentResolver
        return evaluate(
            developerOptionsEnabled = isOn(resolver, Settings.Global.DEVELOPMENT_SETTINGS_ENABLED),
            usbDebuggingEnabled = isOn(resolver, Settings.Global.ADB_ENABLED),
            wirelessDebuggingEnabled = isOn(resolver, ADB_WIFI_ENABLED)
        )
    }

    private fun isOn(resolver: ContentResolver, name: String): Boolean = Settings.Global.getInt(resolver, name, 0) != 0

    internal fun evaluate(
        developerOptionsEnabled: Boolean,
        usbDebuggingEnabled: Boolean,
        wirelessDebuggingEnabled: Boolean
    ): Map<String, Any> {
        val signals = buildList {
            if (developerOptionsEnabled) add("developer_options_enabled")
            if (usbDebuggingEnabled) add("usb_debugging_enabled")
            if (wirelessDebuggingEnabled) add("wireless_debugging_enabled")
        }
        return mapOf("signals" to signals)
    }
}
