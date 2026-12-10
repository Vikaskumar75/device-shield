import XCTest

@testable import device_shield

final class HookDetectorTests: XCTestCase {
  private let cleanImages = [
    "/usr/lib/libSystem.B.dylib",
    "/System/Library/Frameworks/UIKit.framework/UIKit",
    "/private/var/containers/Bundle/Application/X/Runner.app/Frameworks/Flutter.framework/Flutter",
  ]

  private func signals(images: [String]? = nil, dyldInsert: String? = nil) -> [String]? {
    HookDetector.evaluate(imageNames: images ?? cleanImages, dyldInsertLibraries: dyldInsert)[
      "signals"] as? [String]
  }

  func testShouldReportNothingWhenTheProcessIsClean() {
    XCTAssertEqual(signals(), [])
  }

  func testShouldReportFridaWhenTheGadgetIsLoaded() {
    XCTAssertEqual(
      signals(
        images: cleanImages + ["/private/var/containers/Bundle/X/Frameworks/FridaGadget.dylib"]),
      ["frida_in_memory"])
  }

  func testShouldReportAHookLibraryWhenSubstrateIsLoaded() {
    XCTAssertEqual(
      signals(images: cleanImages + ["/Library/MobileSubstrate/MobileSubstrate.dylib"]),
      ["hook_library_in_memory"])
  }

  func testShouldReportAHookLibraryWhenElleKitIsLoaded() {
    XCTAssertEqual(
      signals(images: cleanImages + ["/var/jb/usr/lib/libellekit.dylib"]),
      ["hook_library_in_memory"])
  }

  func testShouldReportTheInsertedLibrariesVariableWhenSet() {
    XCTAssertEqual(signals(dyldInsert: "/tmp/inject.dylib"), ["dyld_env_var"])
  }

  func testShouldIgnoreAnEmptyInsertedLibrariesVariable() {
    XCTAssertEqual(signals(dyldInsert: ""), [])
  }
}
