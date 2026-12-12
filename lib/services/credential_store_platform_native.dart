import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class PlatformCredentialBackend {
  PlatformCredentialBackend({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              iOptions: IOSOptions(
                accountName: 'com.mdslens.app.credentials',
                accessibility: KeychainAccessibility.first_unlock_this_device,
                synchronizable: false,
                label: 'MDSLens credentials',
              ),
              mOptions: MacOsOptions(
                accountName: 'com.mdslens.app.credentials',
                accessibility: KeychainAccessibility.first_unlock_this_device,
                synchronizable: false,
                label: 'MDSLens credentials',
                usesDataProtectionKeychain: false,
              ),
              aOptions: AndroidOptions(
                storageNamespace: 'com.mdslens.app.credentials',
              ),
            );

  final FlutterSecureStorage _storage;
  final Map<String, String?> _knownValues = {};

  Future<String?> read(String key) async {
    final value = defaultTargetPlatform == TargetPlatform.macOS
        ? await const MethodChannel('mdslens/credentials')
            .invokeMethod<String>('read', {'key': key})
        : await _storage.read(key: key);
    _knownValues[key] = value;
    return value;
  }

  Future<String?> authorizeRead(String key) async {
    if (defaultTargetPlatform != TargetPlatform.macOS) return read(key);
    final value = await const MethodChannel('mdslens/credentials')
        .invokeMethod<String>('authorizeRead', {'key': key});
    _knownValues[key] = value;
    return value;
  }

  Future<void> write(String key, String value) async {
    if (_knownValues.containsKey(key) && _knownValues[key] == value) return;
    await _storage.write(key: key, value: value);
    _knownValues[key] = value;
  }

  Future<void> delete(String key) async {
    if (_knownValues.containsKey(key) && _knownValues[key] == null) return;
    await _storage.delete(key: key);
    _knownValues[key] = null;
  }
}
