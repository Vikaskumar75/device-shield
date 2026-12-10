import Foundation
import LocalAuthentication

/// Biometric authentication with LocalAuthentication. Statuses are the names
/// of the Dart enums `BiometricAvailability` and `BiometricResult`.
enum BiometricAuth {
  private static let policy = LAPolicy.deviceOwnerAuthenticationWithBiometrics
  private static let faceIDUsageKey = "NSFaceIDUsageDescription"

  static func availability() -> String {
    let context = LAContext()
    var error: NSError?
    let canEvaluate = context.canEvaluatePolicy(policy, error: &error)
    if isMissingUsageDescription(context) { return "missingUsageDescription" }
    return canEvaluate ? "available" : status(forErrorCode: error?.code)
  }

  /// Shows the system prompt. `completion` is called once, on the main thread.
  static func authenticate(
    reason: String,
    cancelLabel: String,
    completion: @escaping (String) -> Void
  ) {
    let context = LAContext()
    // No "Enter Password" button: this policy is biometrics only.
    context.localizedFallbackTitle = ""
    context.localizedCancelTitle = cancelLabel
    var error: NSError?
    let canEvaluate = context.canEvaluatePolicy(policy, error: &error)
    // Evaluating Face ID without the usage description terminates the app.
    if isMissingUsageDescription(context) {
      completion("missingUsageDescription")
      return
    }
    guard canEvaluate else {
      completion(status(forErrorCode: error?.code))
      return
    }
    context.evaluatePolicy(policy, localizedReason: reason) { success, error in
      let result = success ? "success" : status(forErrorCode: (error as NSError?)?.code)
      DispatchQueue.main.async { completion(result) }
    }
  }

  // biometryType is only set after canEvaluatePolicy has run on the context.
  private static func isMissingUsageDescription(_ context: LAContext) -> Bool {
    context.biometryType == .faceID
      && !hasUsageDescription(Bundle.main.object(forInfoDictionaryKey: faceIDUsageKey))
  }

  static func hasUsageDescription(_ value: Any?) -> Bool {
    guard let text = value as? String else { return false }
    return !text.isEmpty
  }

  static func status(forErrorCode code: Int?) -> String {
    guard let code, let error = LAError.Code(rawValue: code) else { return "error" }
    switch error {
    case .userCancel, .systemCancel, .appCancel, .userFallback:
      return "canceled"
    case .authenticationFailed:
      return "failed"
    case .biometryLockout:
      return "lockedOut"
    case .biometryNotEnrolled:
      return "notEnrolled"
    case .biometryNotAvailable, .passcodeNotSet:
      return "notAvailable"
    default:
      return "error"
    }
  }
}
