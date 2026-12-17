import UIKit
import UniformTypeIdentifiers

/// Copies text that the system removes after a delay and keeps off the
/// user's other devices (Universal Clipboard).
enum SensitiveClipboard {
  static func copy(_ text: String, clearAfter seconds: TimeInterval) {
    // The pasteboard enforces the expiry itself, even if the app is
    // suspended or killed, and only removes this item.
    UIPasteboard.general.setItems(
      [[UTType.utf8PlainText.identifier: text]],
      options: [
        .localOnly: true,
        .expirationDate: Date().addingTimeInterval(seconds),
      ]
    )
  }
}
