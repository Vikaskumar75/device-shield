package com.geekyants.device_shield.storage

import android.content.Context
import android.os.Build
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.AtomicFile
import java.io.File
import java.io.FileNotFoundException
import java.security.GeneralSecurityException
import java.security.KeyStore
import java.security.MessageDigest
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * String key-value storage encrypted with AES-GCM under a key that never
 * leaves the Android Keystore. Each value is a file in the no-backup
 * directory: a backup restored to another device couldn't be decrypted
 * there, because the Keystore key doesn't travel with it.
 *
 * Every method does disk and Keystore work, so callers run it off the main
 * thread. Results are maps for the channel; failures come back as an
 * `error` code instead of an exception.
 */
class SecureStorage(context: Context) {
    private val directory = File(context.noBackupFilesDir, DIRECTORY)

    fun read(key: String): Map<String, Any?> = guarded {
        val bytes = try {
            AtomicFile(fileFor(key)).readFully()
        } catch (ignored: FileNotFoundException) {
            return@guarded mapOf("value" to null)
        }
        mapOf("value" to decrypt(bytes, key))
    }

    fun write(key: String, value: String): Map<String, Any?> = guarded {
        directory.mkdirs()
        val file = AtomicFile(fileFor(key))
        val stream = file.startWrite()
        try {
            stream.write(encrypt(value, key))
            file.finishWrite(stream)
        } catch (error: java.io.IOException) {
            file.failWrite(stream)
            throw error
        }
        emptyMap()
    }

    fun delete(key: String): Map<String, Any?> = guarded {
        AtomicFile(fileFor(key)).delete()
        emptyMap()
    }

    fun deleteAll(): Map<String, Any?> = guarded {
        directory.deleteRecursively()
        emptyMap()
    }

    // File names are hashes, so key names aren't readable on disk either.
    private fun fileFor(key: String): File = File(directory, hashOf(key))

    private fun encrypt(value: String, key: String): ByteArray {
        val cipher = Cipher.getInstance(TRANSFORMATION)
        cipher.init(Cipher.ENCRYPT_MODE, secretKey())
        // The key name is authenticated with the value, so a value file
        // copied over another key's file fails to decrypt.
        cipher.updateAAD(key.toByteArray())
        return cipher.iv + cipher.doFinal(value.toByteArray())
    }

    private fun decrypt(bytes: ByteArray, key: String): String {
        val cipher = Cipher.getInstance(TRANSFORMATION)
        val iv = bytes.copyOfRange(0, IV_BYTES)
        cipher.init(Cipher.DECRYPT_MODE, secretKey(), GCMParameterSpec(TAG_BITS, iv))
        cipher.updateAAD(key.toByteArray())
        return String(cipher.doFinal(bytes, IV_BYTES, bytes.size - IV_BYTES))
    }

    private fun secretKey(): SecretKey {
        val keyStore = KeyStore.getInstance(KEYSTORE).apply { load(null) }
        (keyStore.getKey(KEY_ALIAS, null) as? SecretKey)?.let { return it }

        val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, KEYSTORE)
        generator.init(
            KeyGenParameterSpec.Builder(KEY_ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(KEY_BITS)
                .build()
        )
        return generator.generateKey()
    }

    @Suppress("TooGenericExceptionCaught")
    private fun guarded(operation: () -> Map<String, Any?>): Map<String, Any?> {
        if (!isSupported(Build.VERSION.SDK_INT)) return failure("unsupported", "Needs Android 6.0 or later.")
        return try {
            operation()
        } catch (error: GeneralSecurityException) {
            // Most often a value written under a Keystore key that's gone,
            // such as after the user cleared credentials.
            failure("unreadable", error.javaClass.simpleName)
        } catch (error: Exception) {
            failure("failed", error.javaClass.simpleName)
        }
    }

    internal companion object {
        private const val DIRECTORY = "device_shield_secure_storage"
        private const val KEYSTORE = "AndroidKeyStore"
        private const val KEY_ALIAS = "device_shield_secure_storage"
        private const val TRANSFORMATION = "AES/GCM/NoPadding"
        private const val KEY_BITS = 256
        private const val IV_BYTES = 12
        private const val TAG_BITS = 128

        // Keystore AES keys arrived in Android 6.0.
        fun isSupported(sdkInt: Int): Boolean = sdkInt >= Build.VERSION_CODES.M

        fun hashOf(key: String): String =
            MessageDigest.getInstance("SHA-256").digest(key.toByteArray()).joinToString("") { "%02x".format(it) }

        fun failure(code: String, message: String): Map<String, Any?> = mapOf("error" to code, "message" to message)
    }
}
