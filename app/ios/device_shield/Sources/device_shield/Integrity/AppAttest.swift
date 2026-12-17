import DeviceCheck
import Foundation

/// App Attest key generation, attestation and assertions. Results are
/// dictionaries: `["value": String]` or `["error": name, "code": String]`,
/// where name is a value of the Dart `IntegrityError` enum. Binary results
/// are base64.
enum AppAttest {
  typealias Completion = ([String: Any]) -> Void

  static var isSupported: Bool { DCAppAttestService.shared.isSupported }

  static func generateKey(completion: @escaping Completion) {
    guard isSupported else { return completion(unsupported) }
    DCAppAttestService.shared.generateKey { keyId, error in
      reply(keyId, error, completion)
    }
  }

  static func attestKey(_ keyId: String, clientDataHash: Data, completion: @escaping Completion) {
    guard isSupported else { return completion(unsupported) }
    DCAppAttestService.shared.attestKey(keyId, clientDataHash: clientDataHash) { object, error in
      reply(object?.base64EncodedString(), error, completion)
    }
  }

  static func generateAssertion(
    _ keyId: String, clientDataHash: Data, completion: @escaping Completion
  ) {
    guard isSupported else { return completion(unsupported) }
    let service = DCAppAttestService.shared
    service.generateAssertion(keyId, clientDataHash: clientDataHash) { assertion, error in
      reply(assertion?.base64EncodedString(), error, completion)
    }
  }

  private static let unsupported: [String: Any] = ["error": "unsupported", "code": "isSupported"]

  // DeviceCheck calls back on its own queue; FlutterResult needs main.
  private static func reply(_ value: String?, _ error: Error?, _ completion: @escaping Completion) {
    let result: [String: Any]
    if let value {
      result = ["value": value]
    } else {
      let code = (error as NSError?)?.code
      result = ["error": errorName(forCode: code), "code": code.map(String.init) ?? "unknown"]
    }
    DispatchQueue.main.async { completion(result) }
  }

  static func errorName(forCode code: Int?) -> String {
    guard let code, let error = DCError.Code(rawValue: code) else { return "failed" }
    switch error {
    case .featureUnsupported:
      return "unsupported"
    case .invalidInput, .invalidKey:
      return "invalidRequest"
    case .serverUnavailable:
      return "retryLater"
    default:
      return "failed"
    }
  }
}
