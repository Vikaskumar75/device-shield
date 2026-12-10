package com.geekyants.device_shield.auth

import android.hardware.biometrics.BiometricManager
import android.hardware.biometrics.BiometricPrompt
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

internal class BiometricAuthTest {
    @Test
    fun isSupported_shouldBeFalse_belowAndroid9() {
        assertFalse(BiometricAuth.isSupported(27))
        assertTrue(BiometricAuth.isSupported(28))
    }

    @Test
    fun availabilityOf_shouldBeAvailable_whenTheManagerReportsSuccess() {
        assertEquals("available", BiometricAuth.availabilityOf(BiometricManager.BIOMETRIC_SUCCESS))
    }

    @Test
    fun availabilityOf_shouldBeNotEnrolled_whenNothingIsEnrolled() {
        assertEquals("notEnrolled", BiometricAuth.availabilityOf(BiometricManager.BIOMETRIC_ERROR_NONE_ENROLLED))
    }

    @Test
    fun availabilityOf_shouldBeNotAvailable_whenThereIsNoHardwareOrNoManager() {
        assertEquals("notAvailable", BiometricAuth.availabilityOf(BiometricManager.BIOMETRIC_ERROR_NO_HARDWARE))
        assertEquals("notAvailable", BiometricAuth.availabilityOf(null))
    }

    @Test
    fun fingerprintAvailabilityOf_shouldCheckHardwareBeforeEnrolment() {
        assertEquals("notAvailable", BiometricAuth.fingerprintAvailabilityOf(hasHardware = false, hasEnrolled = true))
        assertEquals("notEnrolled", BiometricAuth.fingerprintAvailabilityOf(hasHardware = true, hasEnrolled = false))
        assertEquals("available", BiometricAuth.fingerprintAvailabilityOf(hasHardware = true, hasEnrolled = true))
    }

    @Test
    fun resultOf_shouldBeCanceled_whenTheUserOrSystemDismissesThePrompt() {
        assertEquals("canceled", BiometricAuth.resultOf(BiometricPrompt.BIOMETRIC_ERROR_USER_CANCELED))
        assertEquals("canceled", BiometricAuth.resultOf(BiometricPrompt.BIOMETRIC_ERROR_CANCELED))
    }

    @Test
    fun resultOf_shouldBeLockedOut_afterTooManyAttempts() {
        assertEquals("lockedOut", BiometricAuth.resultOf(BiometricPrompt.BIOMETRIC_ERROR_LOCKOUT))
        assertEquals("lockedOut", BiometricAuth.resultOf(BiometricPrompt.BIOMETRIC_ERROR_LOCKOUT_PERMANENT))
    }

    @Test
    fun resultOf_shouldBeNotEnrolled_whenNoBiometricIsEnrolled() {
        assertEquals("notEnrolled", BiometricAuth.resultOf(BiometricPrompt.BIOMETRIC_ERROR_NO_BIOMETRICS))
    }

    @Test
    fun resultOf_shouldBeFailed_whenThePromptTimesOut() {
        assertEquals("failed", BiometricAuth.resultOf(BiometricPrompt.BIOMETRIC_ERROR_TIMEOUT))
    }

    @Test
    fun resultOf_shouldBeError_forAnUnknownCode() {
        assertEquals("error", BiometricAuth.resultOf(BiometricPrompt.BIOMETRIC_ERROR_VENDOR))
    }
}
