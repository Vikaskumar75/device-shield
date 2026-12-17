import LocalAuthentication
import XCTest

@testable import device_shield

final class BiometricAuthTests: XCTestCase {
  func testStatus_isCanceled_whenTheUserOrSystemDismissesThePrompt() {
    XCTAssertEqual(BiometricAuth.status(forErrorCode: LAError.Code.userCancel.rawValue), "canceled")
    XCTAssertEqual(
      BiometricAuth.status(forErrorCode: LAError.Code.systemCancel.rawValue), "canceled")
    XCTAssertEqual(
      BiometricAuth.status(forErrorCode: LAError.Code.userFallback.rawValue), "canceled")
  }

  func testStatus_isFailed_whenTheBiometricDoesNotMatch() {
    XCTAssertEqual(
      BiometricAuth.status(forErrorCode: LAError.Code.authenticationFailed.rawValue), "failed")
  }

  func testStatus_isLockedOut_afterTooManyAttempts() {
    XCTAssertEqual(
      BiometricAuth.status(forErrorCode: LAError.Code.biometryLockout.rawValue), "lockedOut")
  }

  func testStatus_isNotEnrolled_whenNoBiometricIsEnrolled() {
    XCTAssertEqual(
      BiometricAuth.status(forErrorCode: LAError.Code.biometryNotEnrolled.rawValue), "notEnrolled")
  }

  func testStatus_isNotAvailable_withoutHardwareOrPasscode() {
    XCTAssertEqual(
      BiometricAuth.status(forErrorCode: LAError.Code.biometryNotAvailable.rawValue), "notAvailable"
    )
    XCTAssertEqual(
      BiometricAuth.status(forErrorCode: LAError.Code.passcodeNotSet.rawValue), "notAvailable")
  }

  func testStatus_isError_forAnUnknownOrMissingCode() {
    XCTAssertEqual(BiometricAuth.status(forErrorCode: 12345), "error")
    XCTAssertEqual(BiometricAuth.status(forErrorCode: nil), "error")
  }

  func testHasUsageDescription_isFalse_whenTheKeyIsMissingOrEmpty() {
    XCTAssertFalse(BiometricAuth.hasUsageDescription(nil))
    XCTAssertFalse(BiometricAuth.hasUsageDescription(""))
    XCTAssertTrue(BiometricAuth.hasUsageDescription("Unlock your account"))
  }
}
