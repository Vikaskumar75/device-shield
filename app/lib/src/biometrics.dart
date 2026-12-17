/// Whether biometric authentication can be used right now.
enum BiometricAvailability {
  /// A biometric is enrolled and the hardware is ready.
  available,

  /// The device has biometric hardware but nothing is enrolled.
  notEnrolled,

  /// Too many failed attempts. iOS only; Android reports this from
  /// [BiometricResult.lockedOut] instead.
  lockedOut,

  /// No usable hardware, the hardware is busy, or (iOS) no passcode is set.
  notAvailable,

  /// The device uses Face ID but your app's `Info.plist` has no
  /// `NSFaceIDUsageDescription`. Add it; without it iOS would terminate the
  /// app on the first prompt.
  missingUsageDescription,

  /// Below Android 9, or a platform without the plugin.
  unsupported,

  /// The availability couldn't be read.
  error,
}

/// The outcome of `DeviceShield.authenticateWithBiometrics`.
///
/// Only [success] means the user authenticated.
enum BiometricResult {
  /// The user authenticated.
  success,

  /// The user tapped cancel, or the system dismissed the prompt (for example
  /// because the app went to the background).
  canceled,

  /// The prompt ended without a match, for example on a timeout.
  failed,

  /// Too many failed attempts; the user must unlock the device first.
  lockedOut,

  /// Nothing is enrolled.
  notEnrolled,

  /// No usable hardware, the hardware is busy, or (iOS) no passcode is set.
  notAvailable,

  /// See [BiometricAvailability.missingUsageDescription].
  missingUsageDescription,

  /// Below Android 9, or a platform without the plugin.
  unsupported,

  /// Anything else, including a prompt that was already showing.
  error,
}
