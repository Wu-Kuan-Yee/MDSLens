import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mdslens/services/credential_store_platform_native.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('mdslens/credentials');
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('macOS startup reads cannot request interactive authorization',
      () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    final calls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      expect(call.arguments, {'key': 'mdslens.login.password'});
      if (call.method == 'read') {
        throw PlatformException(code: 'credential_access_required');
      }
      return 'authorized-secret';
    });
    final backend = PlatformCredentialBackend();
    await expectLater(backend.read('mdslens.login.password'),
        throwsA(isA<PlatformException>()));
    expect(calls, ['read']);
    expect(await backend.authorizeRead('mdslens.login.password'),
        'authorized-secret');
    expect(calls, ['read', 'authorizeRead']);
    // No duplicate plugin write (which could prompt again) for the value that
    // was just read successfully from the native Keychain.
    await backend.write('mdslens.login.password', 'authorized-secret');
  });
}
