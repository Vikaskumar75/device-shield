import Flutter
import UIKit

/// Phase 7 (Platform Layer / Bridge): registers the two dedicated bridge
/// channels — device_shield/native_bridge (FlutterMethodChannel) and
/// device_shield/events (FlutterEventChannel) — alongside the
/// pre-existing device_shield channel from Phase 1, kept unchanged for
/// backward compatibility with getPlatformVersion(). "checkEmulator" (M7,
/// FR-03) and "checkDebugger" (M7, FR-04) are the first two real
/// bridge-channel method handlers; every other bridge method still returns
/// FlutterMethodNotImplemented until its own detector/protection lands.
///
/// Adds `sendEvent` — the outbound half of the callback-routing contract
/// `DefaultNativeBridge` already implements on the Dart side (see
/// default_native_bridge.dart): a future detector/protection calls this
/// with its own callback name and payload; this class only shapes and
/// forwards it, with no interpretation of what either means. Functionally
/// mirrors the Android (`DeviceShieldPlugin.kt`) implementation.
///
/// Screenshot & Screen Recording Protection (see
/// docs/features/SCREENSHOT_SCREEN_RECORDING_PROTECTION.md) adds
/// `setScreenshotProtection`/`isScreenCaptureActive` and starts observing
/// for screenshots/capture-state changes at registration time. Unlike
/// Android, this needs no `ActivityAware`-equivalent lifecycle hook —
/// `UIScreen`/`UIApplication`/`NotificationCenter` are all globally
/// available the instant `register(with:)` runs, so observation can begin
/// immediately rather than waiting for any attachment step.
public class DeviceShieldPlugin: NSObject, FlutterPlugin, FlutterStreamHandler {
  // Phase 7 bridge event sink.
  private var eventSink: FlutterEventSink?

  // Held so onDetachedFromEngine can tear both down, mirroring Android's
  // onDetachedFromEngine cleanup.
  private var bridgeChannel: FlutterMethodChannel?
  private var eventChannel: FlutterEventChannel?

  private var isAuthenticating = false

  public static func register(with registrar: FlutterPluginRegistrar) {
    let instance = DeviceShieldPlugin()

    // Phase 1 legacy channel — untouched, not merged or renamed.
    let channel = FlutterMethodChannel(
      name: "device_shield", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(instance, channel: channel)

    // Phase 7 bridge channels.
    let bridgeChannel = FlutterMethodChannel(
      name: "device_shield/native_bridge",
      binaryMessenger: registrar.messenger()
    )
    registrar.addMethodCallDelegate(instance, channel: bridgeChannel)
    instance.bridgeChannel = bridgeChannel

    let eventChannel = FlutterEventChannel(
      name: "device_shield/events",
      binaryMessenger: registrar.messenger()
    )
    eventChannel.setStreamHandler(instance)
    instance.eventChannel = eventChannel

    instance.startObservingScreenCapture()
    AppSwitcherProtection.start()
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "getPlatformVersion":
      result("iOS " + UIDevice.current.systemVersion)
    case "checkEmulator":
      result(EmulatorDetector.check())
    case "checkDebugger":
      result(DebuggerDetector.check())
    case "checkJailbreak":
      result(JailbreakDetector.check())
    case "checkRoot":
      // "Root" is not an iOS concept — an honest not-applicable answer,
      // never a false "not rooted" (design doc:
      // docs/features/ROOT_JAILBREAK_DETECTION.md).
      result([
        "detected": false,
        "confidence": 0.0,
        "signals": [String](),
        "applicable": false,
      ])
    case "checkDeveloperOptions":
      // iOS has no public API for reading Developer Mode.
      result(["signals": [String](), "applicable": false])
    case "checkHooking":
      // FlutterResult must be called on the main thread; the scan needn't be.
      DispatchQueue.global(qos: .userInitiated).async {
        let response = HookDetector.check()
        DispatchQueue.main.async { result(response) }
      }
    case "checkMockLocation":
      // FR-06: real signal evaluation on both platforms — mock location
      // is a real concept on iOS and Android alike, unlike checkRoot's
      // platform-exclusive concept.
      result(MockLocationDetector.check())
    default:
      handleFeature(call, result: result)
    }
  }

  // Protection, storage, authentication and integrity calls.
  private func handleFeature(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "setScreenshotProtection":
      // Relies on undocumented UIKit behaviour; see ScreenCaptureProtection.
      // `applied` means the technique was installed, not that a capture was
      // observed to be blocked, which only a physical device can show.
      let enabled = (call.arguments as? [String: Any])?["enabled"] as? Bool ?? false
      let applied: Bool
      if enabled {
        applied =
          ScreenCaptureProtection.currentWindow().map {
            ScreenCaptureProtection.enable(protecting: $0)
          } ?? false
      } else {
        ScreenCaptureProtection.disable()
        applied = true
      }
      result(["applied": applied])
    case "isScreenCaptureActive":
      result(ScreenRecordingDetector.check())
    case "copySensitive":
      let arguments = call.arguments as? [String: Any]
      let text = arguments?["text"] as? String ?? ""
      let clearAfterMillis = arguments?["clearAfterMillis"] as? Int ?? 0
      SensitiveClipboard.copy(text, clearAfter: TimeInterval(clearAfterMillis) / 1000)
      result(["copied": true])
    case "setAppSwitcherProtection":
      // Unlike setScreenshotProtection, this is a real, working mechanism
      // on iOS (AppSwitcherProtection's own doc comment) — the first
      // protection call in this SDK that can honestly report
      // `applied: true` here.
      let enabled = (call.arguments as? [String: Any])?["enabled"] as? Bool ?? false
      let applied = enabled ? AppSwitcherProtection.enable() : AppSwitcherProtection.disable()
      result(["applied": applied])
    case "setOverlayProtection":
      // iOS doesn't let other apps draw over yours.
      result(["applied": false, "supported": false])
    case "secureStorageRead", "secureStorageWrite", "secureStorageDelete", "secureStorageDeleteAll":
      handleSecureStorage(call, result: result)
    case "biometricAvailability":
      result(["status": BiometricAuth.availability()])
    case "authenticateWithBiometrics":
      authenticateWithBiometrics(call.arguments as? [String: Any] ?? [:], result: result)
    case "requestPlayIntegrityToken":
      // Play Integrity is Android only; iOS uses App Attest.
      result(["error": "unsupported", "code": "platform"])
    case "appAttestIsSupported":
      result(["value": AppAttest.isSupported])
    case "appAttestGenerateKey":
      AppAttest.generateKey(completion: result)
    case "appAttestAttestKey", "appAttestGenerateAssertion":
      handleAppAttest(call, result: result)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // Keychain calls can block, so they run off the main thread; FlutterResult
  // must be called on it.
  private func handleSecureStorage(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let arguments = call.arguments as? [String: Any]
    let key = arguments?["key"] as? String ?? ""
    let value = arguments?["value"] as? String ?? ""
    DispatchQueue.global(qos: .userInitiated).async {
      let response: [String: Any]
      switch call.method {
      case "secureStorageRead": response = SecureStorage.read(key: key)
      case "secureStorageWrite": response = SecureStorage.write(key: key, value: value)
      case "secureStorageDelete": response = SecureStorage.delete(key: key)
      default: response = SecureStorage.deleteAll()
      }
      DispatchQueue.main.async { result(response) }
    }
  }

  private func authenticateWithBiometrics(
    _ arguments: [String: Any], result: @escaping FlutterResult
  ) {
    // One prompt at a time, as on Android.
    guard !isAuthenticating else {
      result(["status": "error"])
      return
    }
    isAuthenticating = true
    BiometricAuth.authenticate(
      reason: arguments["reason"] as? String ?? "",
      cancelLabel: arguments["cancelLabel"] as? String ?? ""
    ) { status in
      // Captured strongly so the reply is always sent.
      self.isAuthenticating = false
      result(["status": status])
    }
  }

  private func handleAppAttest(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let arguments = call.arguments as? [String: Any] ?? [:]
    guard let keyId = arguments["keyId"] as? String,
      let hash = arguments["clientDataHash"] as? FlutterStandardTypedData
    else {
      result(["error": "invalidRequest", "code": "arguments"])
      return
    }
    if call.method == "appAttestAttestKey" {
      AppAttest.attestKey(keyId, clientDataHash: hash.data, completion: result)
    } else {
      AppAttest.generateAssertion(keyId, clientDataHash: hash.data, completion: result)
    }
  }

  private func startObservingScreenCapture() {
    ScreenshotDetector.start { [weak self] in
      self?.sendEvent(
        callback: "onScreenshotTaken",
        data: [
          "detected": true,
          "confidence": 1.0,
          "signals": ["screenshot_notification"],
        ]
      )
    }
    ScreenRecordingDetector.start { [weak self] isCaptured in
      self?.sendEvent(
        callback: "onScreenCaptureStateChanged",
        data: ["isCaptured": isCaptured]
      )
    }
  }

  public func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink)
    -> FlutterError?
  {
    self.eventSink = events
    return nil
  }

  public func onCancel(withArguments arguments: Any?) -> FlutterError? {
    self.eventSink = nil
    return nil
  }

  /// Sends a native-originated event to Dart, shaped as the
  /// `{"callback": callback, "data": data}` payload `DefaultNativeBridge`
  /// routes by name on the Dart side. A no-op if nothing is currently
  /// listening on the event channel (no subscriber yet, or already torn
  /// down) — matches `FlutterEventSink`'s own optionality rather than
  /// throwing.
  ///
  /// Transport only: `data`'s content is never inspected here. Must be
  /// called on the platform (main) thread — `FlutterEventSink` requires it,
  /// and this method does no thread-hopping of its own; that is the
  /// caller's responsibility once a detector/protection exists to call it.
  func sendEvent(callback: String, data: Any?) {
    eventSink?(["callback": callback, "data": data ?? NSNull()])
  }

  public func detachFromEngine(for registrar: FlutterPluginRegistrar) {
    bridgeChannel?.setMethodCallHandler(nil)
    eventChannel?.setStreamHandler(nil)
    eventSink = nil
    ScreenshotDetector.stop()
    ScreenRecordingDetector.stop()
    AppSwitcherProtection.stop()
  }
}
