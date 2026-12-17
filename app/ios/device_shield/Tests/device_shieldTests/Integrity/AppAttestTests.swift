import DeviceCheck
import XCTest

@testable import device_shield

final class AppAttestTests: XCTestCase {
  func testErrorName_isUnsupported_whenTheFeatureIsUnsupported() {
    XCTAssertEqual(
      AppAttest.errorName(forCode: DCError.Code.featureUnsupported.rawValue), "unsupported")
  }

  func testErrorName_isInvalidRequest_forABadKeyOrInput() {
    XCTAssertEqual(AppAttest.errorName(forCode: DCError.Code.invalidKey.rawValue), "invalidRequest")
    XCTAssertEqual(
      AppAttest.errorName(forCode: DCError.Code.invalidInput.rawValue), "invalidRequest")
  }

  func testErrorName_isRetryLater_whenTheServerIsUnavailable() {
    XCTAssertEqual(
      AppAttest.errorName(forCode: DCError.Code.serverUnavailable.rawValue), "retryLater")
  }

  func testErrorName_isFailed_forUnknownOrMissingCodes() {
    XCTAssertEqual(
      AppAttest.errorName(forCode: DCError.Code.unknownSystemFailure.rawValue), "failed")
    XCTAssertEqual(AppAttest.errorName(forCode: nil), "failed")
  }
}
