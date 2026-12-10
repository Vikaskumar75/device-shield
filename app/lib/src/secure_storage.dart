import 'dart:async';

import 'package:flutter/services.dart';

/// Why a [SecureStorage] call failed.
enum SecureStorageError {
  /// The platform has no secure storage here, such as a platform the
  /// plugin doesn't support.
  unsupported,

  /// A stored value exists but can't be decrypted, for example after the
  /// Android Keystore key was lost. Delete it and write it again.
  unreadable,

  /// The iOS device hasn't been unlocked since it started.
  locked,

  /// Any other platform failure.
  failed,
}

/// Thrown by [SecureStorage] when the platform can't complete a call.
class SecureStorageException implements Exception {
  /// Creates an exception. Normally created by the SDK, not by apps.
  const SecureStorageException(this.error, [this.message]);

  /// What went wrong.
  final SecureStorageError error;

  /// Platform detail, for logs.
  final String? message;

  @override
  String toString() =>
      'SecureStorageException(${error.name}'
      '${message == null ? '' : ': $message'})';
}

/// Encrypted string storage: the Android Keystore with AES-GCM, and the iOS
/// Keychain. Values stay on this device and aren't restored to another one.
///
/// Every method throws [SecureStorageException] if the platform fails.
/// Use it through `DeviceShield.secureStorage`.
final class SecureStorage {
  /// Use `DeviceShield.secureStorage` instead.
  const SecureStorage(this._channel);

  final MethodChannel _channel;

  /// The value stored under [key], or `null` if there's none.
  Future<String?> read(String key) async {
    final response = await _call('secureStorageRead', {'key': key});
    return response['value'] as String?;
  }

  /// Stores [value] under [key], replacing any previous value.
  Future<void> write(String key, String value) =>
      _call('secureStorageWrite', {'key': key, 'value': value});

  /// Removes the value under [key]. Does nothing if there's none.
  Future<void> delete(String key) => _call('secureStorageDelete', {'key': key});

  /// Removes every value this SDK stored.
  Future<void> deleteAll() => _call('secureStorageDeleteAll');

  Future<Map<Object?, Object?>> _call(
    String method, [
    Map<String, Object?>? arguments,
  ]) async {
    final Object? response;
    try {
      response = await _channel.invokeMethod<Object?>(method, arguments);
    } on MissingPluginException {
      throw const SecureStorageException(
        SecureStorageError.unsupported,
        'Not supported on this platform',
      );
    } on PlatformException catch (error) {
      throw SecureStorageException(SecureStorageError.failed, error.message);
    }
    if (response is! Map<Object?, Object?>) {
      throw SecureStorageException(
        SecureStorageError.failed,
        'Unexpected response: $response',
      );
    }
    final code = response['error'];
    if (code is String) {
      throw SecureStorageException(
        SecureStorageError.values.asNameMap()[code] ??
            SecureStorageError.failed,
        response['message'] as String?,
      );
    }
    return response;
  }
}
