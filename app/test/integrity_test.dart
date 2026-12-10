import 'package:device_shield/device_shield.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _methods = MethodChannel('device_shield/native_bridge');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  void answer(Future<Object?>? Function(MethodCall call) handler) {
    messenger.setMockMethodCallHandler(_methods, handler);
  }

  tearDown(() => messenger.setMockMethodCallHandler(_methods, null));

  final hash = Uint8List(AppAttest.clientDataHashLength);

  group('DeviceShield.requestPlayIntegrityToken', () {
    Future<IntegrityResult> request() => DeviceShield.requestPlayIntegrityToken(
      requestHash: 'abc',
      cloudProjectNumber: 123,
    );

    test('should return the token when the platform produces one', () async {
      Object? arguments;
      answer((call) async {
        arguments = call.arguments;
        return {'value': 'token'};
      });

      final result = await request();

      expect(result, isA<IntegritySuccess>());
      expect((result as IntegritySuccess).value, 'token');
      expect(arguments, {'requestHash': 'abc', 'cloudProjectNumber': 123});
    });

    test('should return the error and code when the platform fails', () async {
      answer((_) async => {'error': 'retryLater', 'code': '-3'});

      final result = await request() as IntegrityFailure;

      expect(result.error, IntegrityError.retryLater);
      expect(result.code, '-3');
    });

    test('should return failed for an unknown error name', () async {
      answer((_) async => {'error': 'somethingNew'});

      expect(
        (await request() as IntegrityFailure).error,
        IntegrityError.failed,
      );
    });

    test('should return unsupported when the platform has no plugin', () async {
      answer((_) async => throw MissingPluginException());

      expect(
        (await request() as IntegrityFailure).error,
        IntegrityError.unsupported,
      );
    });

    test('should return failed when the platform throws', () async {
      answer((_) async => throw PlatformException(code: 'boom'));

      final result = await request() as IntegrityFailure;

      expect(result.error, IntegrityError.failed);
      expect(result.code, 'boom');
    });

    test('should reject an empty hash or a bad project number', () {
      expect(
        () => DeviceShield.requestPlayIntegrityToken(
          requestHash: '',
          cloudProjectNumber: 1,
        ),
        throwsArgumentError,
      );
      expect(
        () => DeviceShield.requestPlayIntegrityToken(
          requestHash: 'abc',
          cloudProjectNumber: 0,
        ),
        throwsArgumentError,
      );
    });
  });

  group('AppAttest', () {
    test('should report support from the platform', () async {
      answer((_) async => {'value': true});

      expect(await DeviceShield.appAttest.isSupported(), isTrue);
    });

    test('should report no support when the platform has no plugin', () async {
      answer((_) async => throw MissingPluginException());

      expect(await DeviceShield.appAttest.isSupported(), isFalse);
    });

    test('should send the key id and hash when attesting', () async {
      Object? arguments;
      answer((call) async {
        arguments = call.arguments;
        return {'value': 'YXR0ZXN0YXRpb24='};
      });

      final result = await DeviceShield.appAttest.attestKey('key', hash);

      expect((result as IntegritySuccess).value, 'YXR0ZXN0YXRpb24=');
      expect(arguments, {'keyId': 'key', 'clientDataHash': hash});
    });

    test('should reject a hash that is not 32 bytes', () {
      expect(
        () => DeviceShield.appAttest.generateAssertion('key', Uint8List(16)),
        throwsArgumentError,
      );
    });

    test('should reject an empty key id', () {
      expect(
        () => DeviceShield.appAttest.attestKey('', hash),
        throwsArgumentError,
      );
    });
  });
}
