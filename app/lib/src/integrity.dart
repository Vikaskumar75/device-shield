import 'dart:async';

import 'package:flutter/services.dart';

/// Why an integrity call failed.
enum IntegrityError {
  /// Not available on this platform or device: Play Integrity on iOS, App
  /// Attest on Android, the iOS Simulator, or an unsupported iOS device.
  unsupported,

  /// Google Play or Play services is missing, outdated or not set up, or the
  /// app wasn't installed in a way Play recognises.
  unavailable,

  /// A network, server or transient failure. Retry later, with backoff.
  retryLater,

  /// The request was rejected: a wrong cloud project number, a request hash
  /// that is too long, or an unknown App Attest key.
  invalidRequest,

  /// Anything else.
  failed,
}

/// The outcome of an integrity call.
sealed class IntegrityResult {
  const IntegrityResult();
}

/// A token, key id, attestation or assertion to send to your server.
final class IntegritySuccess extends IntegrityResult {
  /// Creates a success. Normally created by the SDK, not by apps.
  const IntegritySuccess(this.value);

  /// The platform's result. Binary results (attestations, assertions) are
  /// base64.
  final String value;

  @override
  String toString() => 'IntegritySuccess(${value.length} characters)';
}

/// The platform couldn't produce a result.
final class IntegrityFailure extends IntegrityResult {
  /// Creates a failure. Normally created by the SDK, not by apps.
  const IntegrityFailure(this.error, [this.code]);

  /// What went wrong.
  final IntegrityError error;

  /// The platform's own error code, for logs and support.
  final String? code;

  @override
  String toString() =>
      'IntegrityFailure(${error.name}${code == null ? '' : ', $code'})';
}

/// Apple App Attest. iOS 14+ devices only; the Simulator and Android return
/// [IntegrityError.unsupported]. Use it through `DeviceShield.appAttest`.
///
/// The flow: [generateKey] once, [attestKey] once with a server challenge,
/// then [generateAssertion] for each request you want to protect. Your
/// server must verify the attestation and every assertion with Apple's
/// rules; the SDK only produces them.
final class AppAttest {
  /// Use `DeviceShield.appAttest` instead.
  const AppAttest(this._channel);

  final MethodChannel _channel;

  /// The length of a SHA-256 hash, which App Attest requires.
  static const clientDataHashLength = 32;

  /// Whether this device supports App Attest.
  Future<bool> isSupported() async {
    try {
      final response = await _channel.invokeMethod<Object?>(
        'appAttestIsSupported',
      );
      return response is Map<Object?, Object?> && response['value'] == true;
    } on Object {
      return false;
    }
  }

  /// Creates a key in the Secure Enclave and returns its id. Store the id;
  /// keys can't be listed later.
  Future<IntegrityResult> generateKey() => _call('appAttestGenerateKey');

  /// Asks Apple to attest the key. [clientDataHash] is the SHA-256 of data
  /// that includes a one-time challenge from your server.
  Future<IntegrityResult> attestKey(String keyId, Uint8List clientDataHash) =>
      _keyCall('appAttestAttestKey', keyId, clientDataHash);

  /// Signs [clientDataHash], the SHA-256 of a request to your server, with an
  /// attested key.
  Future<IntegrityResult> generateAssertion(
    String keyId,
    Uint8List clientDataHash,
  ) => _keyCall('appAttestGenerateAssertion', keyId, clientDataHash);

  Future<IntegrityResult> _keyCall(
    String method,
    String keyId,
    Uint8List clientDataHash,
  ) {
    if (keyId.isEmpty) {
      throw ArgumentError.value(keyId, 'keyId', 'must not be empty');
    }
    if (clientDataHash.length != clientDataHashLength) {
      throw ArgumentError.value(
        clientDataHash.length,
        'clientDataHash',
        'must be a $clientDataHashLength-byte SHA-256 hash',
      );
    }
    return _call(method, {'keyId': keyId, 'clientDataHash': clientDataHash});
  }

  Future<IntegrityResult> _call(
    String method, [
    Map<String, Object?>? arguments,
  ]) => invokeIntegrity(_channel, method, arguments);
}

// Attestation contacts Apple's or Google's servers, which can take a while
// on a slow network; the SDK's usual 5-second limit would cut it off.
const _integrityTimeout = Duration(seconds: 60);

/// Calls [method] and parses its integrity response. Never throws.
Future<IntegrityResult> invokeIntegrity(
  MethodChannel channel,
  String method, [
  Map<String, Object?>? arguments,
]) async {
  final Object? response;
  try {
    response = await channel
        .invokeMethod<Object?>(method, arguments)
        .timeout(_integrityTimeout);
  } on MissingPluginException {
    return const IntegrityFailure(IntegrityError.unsupported, 'platform');
  } on TimeoutException {
    return const IntegrityFailure(IntegrityError.retryLater, 'timeout');
  } on PlatformException catch (error) {
    return IntegrityFailure(IntegrityError.failed, error.code);
  }
  return _parse(response);
}

IntegrityResult _parse(Object? response) {
  if (response is! Map<Object?, Object?>) {
    return const IntegrityFailure(IntegrityError.failed, 'response');
  }
  final value = response['value'];
  if (value is String) return IntegritySuccess(value);
  final error = IntegrityError.values.asNameMap()[response['error']];
  final code = response['code'];
  return IntegrityFailure(
    error ?? IntegrityError.failed,
    code is String ? code : null,
  );
}
