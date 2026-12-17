package com.geekyants.device_shield.integrity

import android.content.Context
import com.google.android.play.core.integrity.IntegrityManagerFactory
import com.google.android.play.core.integrity.StandardIntegrityException
import com.google.android.play.core.integrity.StandardIntegrityManager.PrepareIntegrityTokenRequest
import com.google.android.play.core.integrity.StandardIntegrityManager.StandardIntegrityTokenProvider
import com.google.android.play.core.integrity.StandardIntegrityManager.StandardIntegrityTokenRequest
import com.google.android.play.core.integrity.model.StandardIntegrityErrorCode

/**
 * Requests Play Integrity tokens with the Standard API. The token is opaque
 * here: only the app's server can decrypt and verify it.
 *
 * Results are maps: `{"value": token}` or `{"error": name, "code": code}`,
 * where name is a value of the Dart `IntegrityError` enum.
 */
internal class PlayIntegrity(context: Context) {
    private val manager = IntegrityManagerFactory.createStandard(context)

    // Preparing a provider takes seconds and Google recommends doing it once,
    // so one is kept per cloud project. Main thread only.
    private val providers = mutableMapOf<Long, StandardIntegrityTokenProvider>()

    fun requestToken(cloudProjectNumber: Long, requestHash: String, onResult: (Map<String, String>) -> Unit) {
        withProvider(cloudProjectNumber, onResult) { provider ->
            request(provider, cloudProjectNumber, requestHash, onResult, retryOnInvalidProvider = true)
        }
    }

    private fun withProvider(
        cloudProjectNumber: Long,
        onResult: (Map<String, String>) -> Unit,
        use: (StandardIntegrityTokenProvider) -> Unit
    ) {
        providers[cloudProjectNumber]?.let { return use(it) }
        val prepare = PrepareIntegrityTokenRequest.builder().setCloudProjectNumber(cloudProjectNumber).build()
        manager.prepareIntegrityToken(prepare)
            .addOnSuccessListener { provider ->
                providers[cloudProjectNumber] = provider
                use(provider)
            }
            .addOnFailureListener { onResult(failureOf(it)) }
    }

    private fun request(
        provider: StandardIntegrityTokenProvider,
        cloudProjectNumber: Long,
        requestHash: String,
        onResult: (Map<String, String>) -> Unit,
        retryOnInvalidProvider: Boolean
    ) {
        val tokenRequest = StandardIntegrityTokenRequest.builder().setRequestHash(requestHash).build()
        provider.request(tokenRequest)
            .addOnSuccessListener { onResult(mapOf("value" to it.token())) }
            .addOnFailureListener { error ->
                val code = (error as? StandardIntegrityException)?.errorCode
                if (code != StandardIntegrityErrorCode.INTEGRITY_TOKEN_PROVIDER_INVALID || !retryOnInvalidProvider) {
                    onResult(failureOf(error))
                    return@addOnFailureListener
                }
                // The provider expired: prepare a new one and try once more.
                providers.remove(cloudProjectNumber)
                withProvider(cloudProjectNumber, onResult) {
                    request(it, cloudProjectNumber, requestHash, onResult, retryOnInvalidProvider = false)
                }
            }
    }

    companion object {
        private fun failureOf(error: Exception): Map<String, String> {
            val code = (error as? StandardIntegrityException)?.errorCode
            return mapOf(
                "error" to (code?.let { errorOf(it) } ?: "failed"),
                "code" to (code?.toString() ?: error.javaClass.simpleName)
            )
        }

        internal fun errorOf(code: Int): String = when (code) {
            StandardIntegrityErrorCode.API_NOT_AVAILABLE,
            StandardIntegrityErrorCode.PLAY_STORE_NOT_FOUND,
            StandardIntegrityErrorCode.APP_NOT_INSTALLED,
            StandardIntegrityErrorCode.PLAY_SERVICES_NOT_FOUND,
            StandardIntegrityErrorCode.APP_UID_MISMATCH,
            StandardIntegrityErrorCode.PLAY_STORE_VERSION_OUTDATED,
            StandardIntegrityErrorCode.PLAY_SERVICES_VERSION_OUTDATED -> "unavailable"

            StandardIntegrityErrorCode.NETWORK_ERROR,
            StandardIntegrityErrorCode.TOO_MANY_REQUESTS,
            StandardIntegrityErrorCode.CANNOT_BIND_TO_SERVICE,
            StandardIntegrityErrorCode.GOOGLE_SERVER_UNAVAILABLE,
            StandardIntegrityErrorCode.CLIENT_TRANSIENT_ERROR,
            StandardIntegrityErrorCode.INTEGRITY_TOKEN_PROVIDER_INVALID,
            StandardIntegrityErrorCode.INTERNAL_ERROR -> "retryLater"

            StandardIntegrityErrorCode.CLOUD_PROJECT_NUMBER_IS_INVALID,
            StandardIntegrityErrorCode.REQUEST_HASH_TOO_LONG -> "invalidRequest"

            else -> "failed"
        }
    }
}
