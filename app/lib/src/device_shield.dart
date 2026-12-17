import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'biometrics.dart';
import 'integrity.dart';
import 'results.dart';
import 'secure_storage.dart';
import 'security_events.dart';

/// Runtime device-security checks and screen protections.
///
/// Every method is static and can be called at any time. There's nothing to
/// initialise. Checks never throw: a check that can't run returns
/// [CheckStatus.failed].
///
/// ```dart
/// final report = await DeviceShield.check();
/// if (report.root.detected) {
///   // e.g. hide sensitive screens or ask for extra verification
/// }
/// ```
abstract final class DeviceShield {
  static const MethodChannel _methods = MethodChannel(
    'device_shield/native_bridge',
  );
  static const EventChannel _events = EventChannel('device_shield/events');

  /// Encrypted key-value storage for strings such as tokens.
  static const SecureStorage secureStorage = SecureStorage(_methods);

  /// Apple App Attest, on iOS devices that support it.
  static const AppAttest appAttest = AppAttest(_methods);

  /// How long a native call may take before it counts as failed.
  @visibleForTesting
  static Duration callTimeout = const Duration(seconds: 5);

  /// Runs every check and returns them together. Checks that don't apply on
  /// this platform come back as [CheckStatus.notApplicable].
  static Future<SecurityReport> check() async {
    final results = await Future.wait<CheckResult>([
      checkRoot(),
      checkJailbreak(),
      checkEmulator(),
      checkDebugger(),
      checkMockLocation(),
      checkHooking(),
    ]);
    return SecurityReport(
      root: results[0],
      jailbreak: results[1],
      emulator: results[2],
      debugger: results[3],
      mockLocation: results[4] as MockLocationResult,
      hooking: results[5],
    );
  }

  /// Checks for root access. Android only; not applicable on iOS.
  static Future<CheckResult> checkRoot() => _check(CheckType.root, 'checkRoot');

  /// Checks for a jailbreak. iOS only; not applicable on Android. Results on
  /// the iOS Simulator are unreliable.
  static Future<CheckResult> checkJailbreak() =>
      _check(CheckType.jailbreak, 'checkJailbreak');

  /// Checks whether the app runs on an Android emulator or the iOS
  /// Simulator.
  static Future<CheckResult> checkEmulator() =>
      _check(CheckType.emulator, 'checkEmulator');

  /// Checks for an attached debugger.
  static Future<CheckResult> checkDebugger() =>
      _check(CheckType.debugger, 'checkDebugger');

  /// Checks whether developer options, USB debugging or wireless debugging
  /// are turned on. Android only; not applicable on iOS.
  ///
  /// Not part of [check]: developer options are on for most developers'
  /// phones and many enthusiasts', so they say little about whether a device
  /// is compromised. Use it when a policy forbids them, such as for payment
  /// screens.
  static Future<CheckResult> checkDeveloperOptions() =>
      _check(CheckType.developerOptions, 'checkDeveloperOptions');

  /// Checks for an instrumentation framework hooking the app: Frida,
  /// Xposed / LSPosed, or Substrate and its successors.
  ///
  /// Frida can attach at any time, so run this at sensitive moments such as
  /// login or payment, not only at start-up. A renamed or hidden framework
  /// can evade it.
  static Future<CheckResult> checkHooking() =>
      _check(CheckType.hooking, 'checkHooking');

  /// Checks for a mocked location. Location-based signals only work if your
  /// app already holds location permission; the SDK never requests it.
  static Future<MockLocationResult> checkMockLocation() async {
    final result = await _runMockLocationCheck();
    _eventHub.add(CheckCompleted(result));
    return result;
  }

  static Future<MockLocationResult> _runMockLocationCheck() async {
    final Map<Object?, Object?> response;
    try {
      response = await _invokeMap('checkMockLocation');
    } on Object catch (error) {
      return MockLocationResult(
        status: CheckStatus.failed,
        error: _describe(error),
      );
    }
    final base = CheckResult.fromSignalIds(
      CheckType.mockLocation,
      _signalIds(response),
    );
    return MockLocationResult(
      status: base.status,
      signals: base.signals,
      locationPermissionGranted: response['permissionGranted'] == true,
      locationAvailable: response['locationAvailable'] == true,
    );
  }

  /// Whether the screen is being recorded, mirrored or shown on an external
  /// display right now. iOS, and Android 15+ once an activity is attached:
  /// `null` where it can't be determined. On Android it means your app is
  /// visible in a recording made with `MediaProjection`, such as the system
  /// screen recorder or casting.
  static Future<bool?> isScreenRecorded() async {
    try {
      final response = await _invokeMap('isScreenCaptureActive');
      if (response['supported'] != true) return null;
      return response['isCaptured'] == true;
    } on Object {
      return null;
    }
  }

  /// Fires after the user takes a screenshot while your app is in the
  /// foreground. Android 14+ and iOS; never fires elsewhere. It can't
  /// prevent the screenshot; see [setScreenshotProtection].
  static Stream<void> get screenshots => _nativeEvents
      .where((event) => event.callback == 'onScreenshotTaken')
      .map((_) {});

  /// Emits `true` when screen recording or mirroring starts and `false` when
  /// it stops. iOS and Android 15+. Emits on changes, not the current state;
  /// call [isScreenRecorded] for that.
  static Stream<bool> get screenRecordingChanges => _nativeEvents
      .where((event) => event.callback == 'onScreenCaptureStateChanged')
      .map((event) => event.data['isCaptured'] == true);

  /// Every security-relevant event in one stream: check results, protection
  /// changes, biometric results, screenshots, screen-recording changes and
  /// obscured taps. Use it to feed your own logging or backend; the SDK
  /// keeps and sends nothing. Events that happen while nobody is listening
  /// are dropped.
  static Stream<SecurityEvent> get events => _eventHub.stream;

  /// Fires when a tap reaches your app through another app's window drawn on
  /// top of it, the pattern tapjacking relies on. Android only; never fires
  /// on iOS. It fires whether or not [setOverlayProtection] is on, so you can
  /// warn the user.
  static Stream<void> get obscuredTouches => _nativeEvents
      .where((event) => event.callback == 'onObscuredTouch')
      .map((_) {});

  /// Copies [text], such as a one-time code or account number, so it doesn't
  /// linger on the clipboard. Returns whether it was copied.
  ///
  /// After [clearAfter], the text is removed, but only if it's still what's
  /// on the clipboard; something the user copied since is left alone. On
  /// iOS the system enforces the expiry and the text stays off the user's
  /// other Apple devices. On Android 13+ the system also hides the clip's
  /// preview. On Android the removal only happens while your app's process
  /// is alive.
  static Future<bool> copySensitive(
    String text, {
    Duration clearAfter = const Duration(minutes: 1),
  }) async {
    if (clearAfter <= Duration.zero) {
      throw ArgumentError.value(clearAfter, 'clearAfter', 'must be positive');
    }
    try {
      final response = await _invokeMap('copySensitive', {
        'text': text,
        'clearAfterMillis': clearAfter.inMilliseconds,
      });
      return response['copied'] == true;
    } on Object {
      return false;
    }
  }

  /// Blocks screenshots and screen recording of your app. On Android this is
  /// `FLAG_SECURE`, which also hides the app in Recents. See the docs site for
  /// iOS support.
  static Future<ProtectionResult> setScreenshotProtection(bool enabled) =>
      _protect(Protection.screenshot, enabled);

  /// Hides your app's content in the app switcher / Recents screen.
  static Future<ProtectionResult> setAppSwitcherProtection(bool enabled) =>
      _protect(Protection.appSwitcher, enabled);

  /// Whether [authenticateWithBiometrics] can succeed right now. Use it to
  /// decide whether to offer biometric sign-in.
  static Future<BiometricAvailability> biometricAvailability() async {
    try {
      final response = await _invokeMap('biometricAvailability');
      return BiometricAvailability.values.asNameMap()[response['status']] ??
          BiometricAvailability.error;
    } on MissingPluginException {
      return BiometricAvailability.unsupported;
    } on Object {
      return BiometricAvailability.error;
    }
  }

  /// Asks the user to authenticate with a strong biometric (fingerprint,
  /// face or iris; Face ID or Touch ID on iOS). There is no passcode
  /// fallback.
  ///
  /// [title] is shown on Android only. [reason] says why you're asking.
  /// Only one prompt can show at a time; a second call returns
  /// [BiometricResult.error].
  ///
  /// The result is a decision made in your app's process, which a hooked or
  /// tampered app can fake. Don't let it alone unlock secrets a server
  /// should protect.
  static Future<BiometricResult> authenticateWithBiometrics({
    required String title,
    required String reason,
    String cancelLabel = 'Cancel',
  }) async {
    for (final (name, value) in [
      ('title', title),
      ('reason', reason),
      ('cancelLabel', cancelLabel),
    ]) {
      if (value.trim().isEmpty) {
        throw ArgumentError.value(value, name, 'must not be empty');
      }
    }
    final result = await _authenticate({
      'title': title,
      'reason': reason,
      'cancelLabel': cancelLabel,
    });
    _eventHub.add(BiometricAuthenticationCompleted(result));
    return result;
  }

  static Future<BiometricResult> _authenticate(
    Map<String, String> arguments,
  ) async {
    try {
      // No timeout: the prompt waits for the user.
      final response = await _methods.invokeMethod<Object?>(
        'authenticateWithBiometrics',
        arguments,
      );
      final status = response is Map<Object?, Object?>
          ? response['status']
          : null;
      return BiometricResult.values.asNameMap()[status] ??
          BiometricResult.error;
    } on MissingPluginException {
      return BiometricResult.unsupported;
    } on Object {
      return BiometricResult.error;
    }
  }

  /// Requests a Play Integrity token (Standard API) for [requestHash], a
  /// hash of the request you want to protect. Android only; iOS returns
  /// [IntegrityError.unsupported].
  ///
  /// [cloudProjectNumber] is the Google Cloud project linked to your app in
  /// the Play Console. Send the token to your server, which decrypts it with
  /// Google and checks the verdicts and the request hash. The token means
  /// nothing until your server has verified it.
  static Future<IntegrityResult> requestPlayIntegrityToken({
    required String requestHash,
    required int cloudProjectNumber,
  }) {
    if (requestHash.isEmpty) {
      throw ArgumentError.value(
        requestHash,
        'requestHash',
        'must not be empty',
      );
    }
    if (cloudProjectNumber <= 0) {
      throw ArgumentError.value(
        cloudProjectNumber,
        'cloudProjectNumber',
        'must be positive',
      );
    }
    return invokeIntegrity(_methods, 'requestPlayIntegrityToken', {
      'requestHash': requestHash,
      'cloudProjectNumber': cloudProjectNumber,
    });
  }

  static Future<CheckResult> _check(CheckType type, String method) async {
    final result = await _runCheck(type, method);
    _eventHub.add(CheckCompleted(result));
    return result;
  }

  static Future<CheckResult> _runCheck(CheckType type, String method) async {
    final Map<Object?, Object?> response;
    try {
      response = await _invokeMap(method);
    } on Object catch (error) {
      return CheckResult(
        type: type,
        status: CheckStatus.failed,
        error: _describe(error),
      );
    }
    if (response['applicable'] == false) {
      return CheckResult(type: type, status: CheckStatus.notApplicable);
    }
    return CheckResult.fromSignalIds(type, _signalIds(response));
  }

  /// Protects your app from tapjacking. On Android, taps that pass through
  /// another app's window are dropped, and on Android 12+ other apps' overlay
  /// windows are hidden while your app is showing. Unsupported on iOS, where
  /// other apps can't draw over yours.
  static Future<ProtectionResult> setOverlayProtection(bool enabled) =>
      _protect(Protection.overlay, enabled);

  static Future<ProtectionResult> _protect(
    Protection protection,
    bool enabled,
  ) async {
    final result = await _applyProtection(protection, enabled);
    _eventHub.add(
      ProtectionChanged(
        protection: protection,
        enabled: enabled,
        result: result,
      ),
    );
    return result;
  }

  static Future<ProtectionResult> _applyProtection(
    Protection protection,
    bool enabled,
  ) async {
    final method = switch (protection) {
      Protection.screenshot => 'setScreenshotProtection',
      Protection.appSwitcher => 'setAppSwitcherProtection',
      Protection.overlay => 'setOverlayProtection',
    };
    try {
      final response = await _invokeMap(method, {'enabled': enabled});
      if (response['supported'] == false) return ProtectionResult.unsupported;
      return response['applied'] == true
          ? ProtectionResult.applied
          : ProtectionResult.failed;
    } on MissingPluginException {
      return ProtectionResult.unsupported;
    } on Object {
      return ProtectionResult.failed;
    }
  }

  static Future<Map<Object?, Object?>> _invokeMap(
    String method, [
    Map<String, Object?>? arguments,
  ]) async {
    final response = await _methods
        .invokeMethod<Object?>(method, arguments)
        .timeout(callTimeout);
    if (response is! Map<Object?, Object?>) {
      throw FormatException('Unexpected response from $method: $response');
    }
    return response;
  }

  static List<String> _signalIds(Map<Object?, Object?> response) =>
      (response['signals'] as List<Object?>? ?? const [])
          .whereType<String>()
          .toList();

  static String _describe(Object error) => switch (error) {
    MissingPluginException() => 'Not supported on this platform',
    TimeoutException() => 'Timed out after ${callTimeout.inSeconds}s',
    PlatformException(:final code, :final message) =>
      message == null ? code : '$code: $message',
    _ => '$error',
  };

  static final SecurityEventHub _eventHub = SecurityEventHub(
    () => _nativeEvents
        .map(_securityEventOf)
        .where((event) => event != null)
        .cast<SecurityEvent>(),
  );

  static SecurityEvent? _securityEventOf(_NativeEvent event) =>
      switch (event.callback) {
        'onScreenshotTaken' => ScreenshotTaken(),
        'onScreenCaptureStateChanged' => ScreenRecordingChanged(
          isRecorded: event.data['isCaptured'] == true,
        ),
        'onObscuredTouch' => ObscuredTouchDetected(),
        _ => null,
      };

  // One shared native subscription: an EventChannel supports a single active
  // listener, so every public stream is derived from this one.
  static final Stream<_NativeEvent> _nativeEvents = _events
      .receiveBroadcastStream()
      .map(_NativeEvent.parse)
      .where((event) => event != null)
      .cast<_NativeEvent>();
}

class _NativeEvent {
  const _NativeEvent(this.callback, this.data);

  final String callback;
  final Map<Object?, Object?> data;

  static _NativeEvent? parse(Object? raw) {
    if (raw is! Map<Object?, Object?>) return null;
    final callback = raw['callback'];
    if (callback is! String) return null;
    final data = raw['data'];
    return _NativeEvent(
      callback,
      data is Map<Object?, Object?> ? data : const {},
    );
  }
}
