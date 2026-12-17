package com.geekyants.device_shield.detection

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

internal class ScreenRecordingDetectorTest {
    @Test
    fun isSupported_shouldBeFalse_belowAndroid15() {
        assertFalse(ScreenRecordingDetector.isSupported(34))
    }

    @Test
    fun isSupported_shouldBeTrue_fromAndroid15() {
        assertTrue(ScreenRecordingDetector.isSupported(35))
    }

    @Test
    fun evaluate_shouldReportUnsupported_belowAndroid15() {
        val result = ScreenRecordingDetector.evaluate(supported = false, recorded = null)

        assertEquals(false, result["supported"])
        assertEquals(false, result["isCaptured"])
    }

    @Test
    fun evaluate_shouldReportUnsupported_whenNotObserving() {
        val result = ScreenRecordingDetector.evaluate(supported = true, recorded = null)

        assertEquals(false, result["supported"])
    }

    @Test
    fun evaluate_shouldReportTheObservedState_whenObserving() {
        assertEquals(
            mapOf("supported" to true, "isCaptured" to true),
            ScreenRecordingDetector.evaluate(supported = true, recorded = true)
        )
        assertEquals(
            mapOf("supported" to true, "isCaptured" to false),
            ScreenRecordingDetector.evaluate(supported = true, recorded = false)
        )
    }
}
