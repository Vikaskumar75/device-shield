package com.geekyants.device_shield.storage

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotEquals
import kotlin.test.assertTrue

internal class SecureStorageTest {
    @Test
    fun isSupported_shouldBeFalse_belowAndroid6() {
        assertFalse(SecureStorage.isSupported(22))
    }

    @Test
    fun isSupported_shouldBeTrue_fromAndroid6() {
        assertTrue(SecureStorage.isSupported(23))
    }

    @Test
    fun hashOf_shouldGiveAFileNameThatHidesTheKey() {
        val name = SecureStorage.hashOf("refresh_token")

        assertEquals(64, name.length)
        assertTrue(name.all { it in '0'..'9' || it in 'a'..'f' })
        assertEquals(name, SecureStorage.hashOf("refresh_token"))
        assertNotEquals(name, SecureStorage.hashOf("refresh_token2"))
    }
}
