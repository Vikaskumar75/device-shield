package com.geekyants.device_shield.auth

import android.app.Activity
import android.content.Context
import android.hardware.biometrics.BiometricManager
import android.hardware.biometrics.BiometricPrompt
import android.hardware.fingerprint.FingerprintManager
import android.os.Build
import android.os.CancellationSignal

/** What the prompt shows. Android requires a non-empty title and cancel label. */
internal data class BiometricRequest(val title: String, val reason: String, val cancelLabel: String)

/**
 * Biometric authentication with the framework BiometricPrompt (Android 9+).
 * Statuses are the names of the Dart enums `BiometricAvailability` and
 * `BiometricResult`.
 */
internal class BiometricAuth {
    private var cancellation: CancellationSignal? = null
    private var onResult: ((String) -> Unit)? = null

    val isBusy: Boolean get() = onResult != null

    /** Shows the prompt. [onResult] is called once, on the main thread. */
    fun authenticate(activity: Activity, request: BiometricRequest, onResult: (String) -> Unit) {
        val signal = CancellationSignal()
        cancellation = signal
        this.onResult = onResult
        try {
            buildPrompt(activity, request, signal).authenticate(signal, activity.mainExecutor, callback(signal))
        } catch (ignored: IllegalArgumentException) {
            // build() rejects an empty title or cancel label.
            finish(signal, STATUS_ERROR)
        }
    }

    /** Dismisses a prompt that is showing and reports it as canceled. */
    fun cancel() {
        val signal = cancellation ?: return
        signal.cancel()
        finish(signal, STATUS_CANCELED)
    }

    // Callbacks from an earlier, canceled prompt can still arrive; only the
    // current prompt's signal may finish the request.
    private fun finish(signal: CancellationSignal, status: String) {
        if (signal !== cancellation) return
        val callback = onResult ?: return
        onResult = null
        cancellation = null
        callback(status)
    }

    private fun buildPrompt(
        activity: Activity,
        request: BiometricRequest,
        signal: CancellationSignal
    ): BiometricPrompt {
        val builder = BiometricPrompt.Builder(activity)
            .setTitle(request.title)
            .setDescription(request.reason)
            // The framework calls only this listener for the button, never
            // onAuthenticationError.
            .setNegativeButton(request.cancelLabel, activity.mainExecutor) { _, _ ->
                finish(signal, STATUS_CANCELED)
            }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            builder.setAllowedAuthenticators(BiometricManager.Authenticators.BIOMETRIC_STRONG)
        }
        return builder.build()
    }

    private fun callback(signal: CancellationSignal) = object : BiometricPrompt.AuthenticationCallback() {
        override fun onAuthenticationSucceeded(result: BiometricPrompt.AuthenticationResult?) {
            finish(signal, STATUS_SUCCESS)
        }

        override fun onAuthenticationError(errorCode: Int, errString: CharSequence?) {
            finish(signal, resultOf(errorCode))
        }

        // onAuthenticationFailed is a single non-match with the prompt still
        // showing, so it is deliberately not overridden.
    }

    companion object {
        const val STATUS_SUCCESS = "success"
        const val STATUS_CANCELED = "canceled"
        const val STATUS_UNSUPPORTED = "unsupported"
        const val STATUS_ERROR = "error"
        private const val STATUS_NOT_ENROLLED = "notEnrolled"
        private const val STATUS_NOT_AVAILABLE = "notAvailable"

        fun isSupported(sdkInt: Int): Boolean = sdkInt >= Build.VERSION_CODES.P

        fun availability(context: Context): String {
            val sdkInt = Build.VERSION.SDK_INT
            if (!isSupported(sdkInt)) return STATUS_UNSUPPORTED
            return when {
                sdkInt >= Build.VERSION_CODES.R -> availabilityOf(
                    context.getSystemService(BiometricManager::class.java)
                        ?.canAuthenticate(BiometricManager.Authenticators.BIOMETRIC_STRONG)
                )

                sdkInt == Build.VERSION_CODES.Q -> availabilityOf(
                    @Suppress("DEPRECATION")
                    context.getSystemService(BiometricManager::class.java)?.canAuthenticate()
                )

                else -> fingerprintAvailability(context)
            }
        }

        // Android 9 has BiometricPrompt but no BiometricManager. Its prompt
        // supports fingerprints only, so FingerprintManager gives the answer;
        // USE_BIOMETRIC is enough for these calls.
        @Suppress("DEPRECATION")
        private fun fingerprintAvailability(context: Context): String {
            val manager = context.getSystemService(FingerprintManager::class.java)
            return fingerprintAvailabilityOf(
                hasHardware = manager?.isHardwareDetected == true,
                hasEnrolled = manager?.hasEnrolledFingerprints() == true
            )
        }

        internal fun fingerprintAvailabilityOf(hasHardware: Boolean, hasEnrolled: Boolean): String = when {
            !hasHardware -> STATUS_NOT_AVAILABLE
            !hasEnrolled -> STATUS_NOT_ENROLLED
            else -> "available"
        }

        internal fun availabilityOf(code: Int?): String = when (code) {
            BiometricManager.BIOMETRIC_SUCCESS -> "available"

            BiometricManager.BIOMETRIC_ERROR_NONE_ENROLLED -> STATUS_NOT_ENROLLED

            // No hardware, hardware busy, a security update required, or a
            // status the platform can't determine.
            else -> STATUS_NOT_AVAILABLE
        }

        internal fun resultOf(errorCode: Int): String = when (errorCode) {
            BiometricPrompt.BIOMETRIC_ERROR_CANCELED,
            BiometricPrompt.BIOMETRIC_ERROR_USER_CANCELED -> STATUS_CANCELED

            BiometricPrompt.BIOMETRIC_ERROR_LOCKOUT,
            BiometricPrompt.BIOMETRIC_ERROR_LOCKOUT_PERMANENT -> "lockedOut"

            BiometricPrompt.BIOMETRIC_ERROR_NO_BIOMETRICS -> STATUS_NOT_ENROLLED

            BiometricPrompt.BIOMETRIC_ERROR_HW_UNAVAILABLE,
            BiometricPrompt.BIOMETRIC_ERROR_HW_NOT_PRESENT,
            BiometricPrompt.BIOMETRIC_ERROR_SECURITY_UPDATE_REQUIRED -> STATUS_NOT_AVAILABLE

            BiometricPrompt.BIOMETRIC_ERROR_TIMEOUT,
            BiometricPrompt.BIOMETRIC_ERROR_UNABLE_TO_PROCESS -> "failed"

            else -> STATUS_ERROR
        }
    }
}
