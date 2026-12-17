package com.geekyants.device_shield.detection

import kotlin.test.Test
import kotlin.test.assertEquals

internal class DeveloperOptionsDetectorTest {
    private fun signals(
        developerOptions: Boolean = false,
        usbDebugging: Boolean = false,
        wirelessDebugging: Boolean = false
    ): Any? = DeveloperOptionsDetector.evaluate(
        developerOptionsEnabled = developerOptions,
        usbDebuggingEnabled = usbDebugging,
        wirelessDebuggingEnabled = wirelessDebugging
    )["signals"]

    @Test
    fun evaluate_shouldReportNoSignals_whenEverySettingIsOff() {
        assertEquals(emptyList<String>(), signals())
    }

    @Test
    fun evaluate_shouldReportDeveloperOptions_whenOnlyTheyAreOn() {
        assertEquals(listOf("developer_options_enabled"), signals(developerOptions = true))
    }

    @Test
    fun evaluate_shouldReportEverySetting_whenAllAreOn() {
        assertEquals(
            listOf("developer_options_enabled", "usb_debugging_enabled", "wireless_debugging_enabled"),
            signals(developerOptions = true, usbDebugging = true, wirelessDebugging = true)
        )
    }

    @Test
    fun evaluate_shouldReportDebugging_whenDeveloperOptionsReadAsOff() {
        assertEquals(
            listOf("usb_debugging_enabled", "wireless_debugging_enabled"),
            signals(usbDebugging = true, wirelessDebugging = true)
        )
    }
}
