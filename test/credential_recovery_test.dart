import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mdslens/models/app_state.dart';
import 'package:mdslens/services/credential_store.dart';
import 'package:mdslens/services/user_data_store.dart';

class LockedCredentials extends MemoryCredentialStore
    implements AuthorizableCredentialStore {
  bool authorized = false;
  final mutations = <String>[];
  LockedCredentials()
      : super({
          'mdslens.login.password': 'saved-password',
          'mdslens.login.token': 'saved-token',
          'mdslens.ssh.password': 'ssh-secret',
        });
  @override
  Future<String?> read(String key) async {
    if (!authorized) throw StateError('Keychain access denied');
    return super.read(key);
  }

  @override
  Future<String?> authorizeRead(String key) async {
    authorized = true;
    return values[key];
  }

  @override
  Future<void> write(String key, String value) async {
    mutations.add(key);
    await super.write(key, value);
  }

  @override
  Future<void> delete(String key) async {
    mutations.add(key);
    await super.delete(key);
  }
}

void main() {
  setUp(() {
    UserDataStore.disableFileStorageForTests = true;
    SharedPreferences.setMockInitialValues({});
  });
  test(
      'unreadable secrets survive settings saves and can be explicitly restored',
      () async {
    final vault = LockedCredentials();
    final app = AppState(credentialStore: vault);
    await app.preferencesReady;
    addTearDown(app.dispose);
    expect(app.loginCredentialAccessRequired, isTrue);
    expect(app.sshCredentialAccessRequired, isTrue);
    await app.savePreferences();
    expect(vault.mutations, isEmpty);
    await app.authorizeSavedCredentials(ssh: false);
    expect(app.loginCredentialAccessRequired, isFalse);
    expect(app.loginPass, 'saved-password');
    expect(app.sshCredentialAccessRequired, isTrue);
    await app.authorizeSavedCredentials(ssh: true);
    expect(app.sshPass, 'ssh-secret');
    expect(app.sshCredentialAccessRequired, isFalse);
  });

  test('explicit logout deletes previously inaccessible login secrets',
      () async {
    final vault = LockedCredentials();
    final app = AppState(credentialStore: vault);
    await app.preferencesReady;
    addTearDown(app.dispose);
    app.logout();
    await app.savePreferences();
    expect(vault.values['mdslens.login.password'], isNull);
    expect(vault.values['mdslens.login.token'], isNull);
    expect(vault.values['mdslens.ssh.password'], 'ssh-secret');
  });

  test('disabling remember credentials explicitly erases inaccessible login',
      () async {
    final vault = LockedCredentials();
    final app = AppState(credentialStore: vault);
    await app.preferencesReady;
    addTearDown(app.dispose);
    app.rememberLogin = false;
    await app.savePreferences();
    expect(vault.values['mdslens.login.password'], isNull);
    expect(vault.values['mdslens.login.token'], isNull);
    expect(vault.values['mdslens.ssh.password'], 'ssh-secret');
  });
}
