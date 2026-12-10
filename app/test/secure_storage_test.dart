import 'package:device_shield/device_shield.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _methods = MethodChannel('device_shield/native_bridge');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  void answer(Object? Function(MethodCall call) handler) {
    messenger.setMockMethodCallHandler(_methods, (call) async {
      final value = handler(call);
      if (value is Exception) throw value;
      return value;
    });
  }

  tearDown(() => messenger.setMockMethodCallHandler(_methods, null));

  group('SecureStorage', () {
    test('should return the stored value when one exists', () async {
      answer((call) => {'value': 'token-${(call.arguments as Map)['key']}'});

      expect(await DeviceShield.secureStorage.read('a'), 'token-a');
    });

    test('should return null when nothing is stored', () async {
      answer((_) => {'value': null});

      expect(await DeviceShield.secureStorage.read('a'), isNull);
    });

    test('should send the key and value when writing', () async {
      MethodCall? received;
      answer((call) {
        received = call;
        return <String, Object?>{};
      });

      await DeviceShield.secureStorage.write('a', 'secret');

      expect(received?.method, 'secureStorageWrite');
      expect(received?.arguments, {'key': 'a', 'value': 'secret'});
    });

    test('should throw a typed error when the value is unreadable', () {
      answer((_) => {'error': 'unreadable', 'message': 'AEADBadTagException'});

      expect(
        DeviceShield.secureStorage.read('a'),
        throwsA(
          isA<SecureStorageException>().having(
            (e) => e.error,
            'error',
            SecureStorageError.unreadable,
          ),
        ),
      );
    });

    test('should map an unknown error code to failed', () {
      answer((_) => {'error': 'something_new'});

      expect(
        DeviceShield.secureStorage.delete('a'),
        throwsA(
          isA<SecureStorageException>().having(
            (e) => e.error,
            'error',
            SecureStorageError.failed,
          ),
        ),
      );
    });

    test('should throw unsupported on a platform without the plugin', () {
      messenger.setMockMethodCallHandler(_methods, null);

      expect(
        DeviceShield.secureStorage.deleteAll(),
        throwsA(
          isA<SecureStorageException>().having(
            (e) => e.error,
            'error',
            SecureStorageError.unsupported,
          ),
        ),
      );
    });
  });
}
