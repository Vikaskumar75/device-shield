package com.geekyants.device_shield.protection

import com.geekyants.device_shield.protection.SensitiveClipboard.Decision
import kotlin.test.Test
import kotlin.test.assertEquals

internal class SensitiveClipboardTest {
    private val ours = "device_shield:1234"

    @Test
    fun decide_shouldClear_whenTheClipboardStillHoldsOurClip() {
        assertEquals(Decision.CLEAR, SensitiveClipboard.decide(ours, ours, retriesLeft = 5))
    }

    @Test
    fun decide_shouldLeaveIt_whenTheUserCopiedSomethingElse() {
        assertEquals(Decision.LEAVE, SensitiveClipboard.decide("", ours, retriesLeft = 5))
        assertEquals(Decision.LEAVE, SensitiveClipboard.decide("device_shield:5678", ours, retriesLeft = 5))
    }

    @Test
    fun decide_shouldRetry_whenTheClipboardCannotBeRead() {
        assertEquals(Decision.RETRY, SensitiveClipboard.decide(null, ours, retriesLeft = 5))
    }

    @Test
    fun decide_shouldGiveUp_whenRetriesRunOut() {
        assertEquals(Decision.LEAVE, SensitiveClipboard.decide(null, ours, retriesLeft = 0))
    }
}
