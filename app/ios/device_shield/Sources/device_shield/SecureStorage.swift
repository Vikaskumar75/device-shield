import Foundation
import Security

/// String key-value storage in the Keychain. Items are readable after the
/// first unlock and stay on this device: they're left out of backups that
/// restore to another device.
///
/// Results are dictionaries for the channel; failures come back as an
/// `error` code instead of an exception.
enum SecureStorage {
  private static let service = "device_shield.secure_storage"

  static func read(key: String) -> [String: Any] {
    var query = baseQuery(key: key)
    query[kSecReturnData as String] = true
    query[kSecMatchLimit as String] = kSecMatchLimitOne

    var item: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &item)
    if status == errSecItemNotFound { return ["value": NSNull()] }
    guard status == errSecSuccess else { return failure(status) }
    guard let data = item as? Data, let value = String(data: data, encoding: .utf8) else {
      return ["error": "unreadable", "message": "Stored value isn't UTF-8"]
    }
    return ["value": value]
  }

  static func write(key: String, value: String) -> [String: Any] {
    let attributes: [String: Any] = [
      kSecValueData as String: Data(value.utf8),
      kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
    ]
    let status = SecItemUpdate(baseQuery(key: key) as CFDictionary, attributes as CFDictionary)
    if status == errSecSuccess { return [:] }
    guard status == errSecItemNotFound else { return failure(status) }

    let added = SecItemAdd(baseQuery(key: key).merging(attributes) { $1 } as CFDictionary, nil)
    return added == errSecSuccess ? [:] : failure(added)
  }

  static func delete(key: String) -> [String: Any] {
    remove(baseQuery(key: key))
  }

  static func deleteAll() -> [String: Any] {
    remove([
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
    ])
  }

  private static func remove(_ query: [String: Any]) -> [String: Any] {
    let status = SecItemDelete(query as CFDictionary)
    return status == errSecSuccess || status == errSecItemNotFound ? [:] : failure(status)
  }

  private static func baseQuery(key: String) -> [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: key,
    ]
  }

  private static func failure(_ status: OSStatus) -> [String: Any] {
    let message = SecCopyErrorMessageString(status, nil) as String? ?? "OSStatus \(status)"
    // errSecInteractionNotAllowed: the device hasn't been unlocked since boot.
    let code = status == errSecInteractionNotAllowed ? "locked" : "failed"
    return ["error": code, "message": message]
  }
}
