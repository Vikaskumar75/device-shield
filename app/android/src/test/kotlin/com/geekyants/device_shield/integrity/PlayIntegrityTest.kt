package com.geekyants.device_shield.integrity

import com.google.android.play.core.integrity.model.StandardIntegrityErrorCode
import kotlin.test.Test
import kotlin.test.assertEquals

internal class PlayIntegrityTest {
    @Test
    fun errorOf_shouldBeUnavailable_whenPlayIsMissingOrOutdated() {
        assertEquals("unavailable", PlayIntegrity.errorOf(StandardIntegrityErrorCode.PLAY_STORE_NOT_FOUND))
        assertEquals("unavailable", PlayIntegrity.errorOf(StandardIntegrityErrorCode.PLAY_SERVICES_VERSION_OUTDATED))
    }

    @Test
    fun errorOf_shouldBeRetryLater_forNetworkAndServerProblems() {
        assertEquals("retryLater", PlayIntegrity.errorOf(StandardIntegrityErrorCode.NETWORK_ERROR))
        assertEquals("retryLater", PlayIntegrity.errorOf(StandardIntegrityErrorCode.TOO_MANY_REQUESTS))
        assertEquals("retryLater", PlayIntegrity.errorOf(StandardIntegrityErrorCode.INTERNAL_ERROR))
    }

    @Test
    fun errorOf_shouldBeInvalidRequest_forABadProjectNumberOrHash() {
        assertEquals(
            "invalidRequest",
            PlayIntegrity.errorOf(StandardIntegrityErrorCode.CLOUD_PROJECT_NUMBER_IS_INVALID)
        )
        assertEquals("invalidRequest", PlayIntegrity.errorOf(StandardIntegrityErrorCode.REQUEST_HASH_TOO_LONG))
    }

    @Test
    fun errorOf_shouldBeFailed_forAnUnknownCode() {
        assertEquals("failed", PlayIntegrity.errorOf(-999))
    }
}
