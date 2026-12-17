package com.geekyants.device_shield.detection

import android.view.MotionEvent
import kotlin.test.Test
import kotlin.test.assertFalse
import kotlin.test.assertTrue

internal class ObscuredTouchDetectorTest {
    @Test
    fun isObscuredTap_shouldBeTrue_whenATapPassesThroughAnotherWindow() {
        assertTrue(
            ObscuredTouchDetector.isObscuredTap(MotionEvent.ACTION_DOWN, MotionEvent.FLAG_WINDOW_IS_OBSCURED)
        )
    }

    @Test
    fun isObscuredTap_shouldBeFalse_whenTheTouchIsUnobscured() {
        assertFalse(ObscuredTouchDetector.isObscuredTap(MotionEvent.ACTION_DOWN, 0))
    }

    @Test
    fun isObscuredTap_shouldBeFalse_whenAWindowCoversOnlyAnotherPartOfTheApp() {
        assertFalse(
            ObscuredTouchDetector.isObscuredTap(
                MotionEvent.ACTION_DOWN,
                MotionEvent.FLAG_WINDOW_IS_PARTIALLY_OBSCURED
            )
        )
    }

    @Test
    fun isObscuredTap_shouldBeFalse_forTheRestOfAGesture() {
        assertFalse(
            ObscuredTouchDetector.isObscuredTap(MotionEvent.ACTION_MOVE, MotionEvent.FLAG_WINDOW_IS_OBSCURED)
        )
    }
}
