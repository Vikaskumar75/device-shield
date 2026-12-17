package com.geekyants.device_shield.protection

import kotlin.test.Test
import kotlin.test.assertFalse
import kotlin.test.assertTrue

internal class OverlayProtectionTest {
    @Test
    fun canHideOverlays_shouldBeFalse_belowAndroid12() {
        assertFalse(OverlayProtection.canHideOverlays(30))
    }

    @Test
    fun canHideOverlays_shouldBeTrue_fromAndroid12() {
        assertTrue(OverlayProtection.canHideOverlays(31))
    }
}
