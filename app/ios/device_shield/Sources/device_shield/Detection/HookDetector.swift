import Foundation
import MachO

/// Looks for instrumentation frameworks loaded into this process: Frida
/// (gadget or agent) and Substrate and its successors.
///
/// String matching on loaded image names only. A renamed build defeats it,
/// and the check itself can be hooked; it raises the cost of an attack,
/// nothing more.
enum HookDetector {
  private static let fridaImages = ["fridagadget", "frida-gadget", "frida-agent", "libfrida"]
  private static let hookImages = [
    "mobilesubstrate", "libsubstrate", "substrateloader", "substrateinserter",
    "libhooker", "libsubstitute", "ellekit", "libcycript",
  ]

  static func check() -> [String: Any] {
    evaluate(
      imageNames: loadedImageNames(),
      dyldInsertLibraries: ProcessInfo.processInfo.environment["DYLD_INSERT_LIBRARIES"]
    )
  }

  static func evaluate(imageNames: [String], dyldInsertLibraries: String?) -> [String: Any] {
    let images = imageNames.map { $0.lowercased() }
    var signals: [String] = []

    if images.contains(where: { image in fridaImages.contains { image.contains($0) } }) {
      signals.append("frida_in_memory")
    }
    if images.contains(where: { image in hookImages.contains { image.contains($0) } }) {
      signals.append("hook_library_in_memory")
    }
    if !(dyldInsertLibraries ?? "").isEmpty {
      signals.append("dyld_env_var")
    }
    return ["signals": signals]
  }

  private static func loadedImageNames() -> [String] {
    (0..<_dyld_image_count()).compactMap { index in
      _dyld_get_image_name(index).map { String(cString: $0) }
    }
  }
}
