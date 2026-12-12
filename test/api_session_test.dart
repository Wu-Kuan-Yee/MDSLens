import 'dart:async';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mdslens/models/app_state.dart';
import 'package:mdslens/services/user_data_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    UserDataStore.disableFileStorageForTests = true;
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
  });

  test('latest shot identifies HTTP and application authentication failures',
      () {
    for (final code in [21000, '21000', 401, 403]) {
      expect(() => decodeLatestShotResponse('{"code":"$code"}'),
          throwsA(isA<ApiSignInRequiredException>()));
    }
    for (final status in [401, 403]) {
      expect(() => decodeLatestShotResponse('', httpStatus: status),
          throwsA(isA<ApiSignInRequiredException>()));
    }
  });

  test('latest shot expiry invalidates session while retaining configuration',
      () async {
    final app = AppState(latestShotWorker: (_, __, ___) async {
      throw const ApiSignInRequiredException();
    });
    await app.preferencesReady;
    addTearDown(app.dispose);
    app.setLoggedIn(true, 'expired-token');
    final columns = app.columns;
    await app.fetchLatestShot();
    expect(app.hasActiveSession, isFalse);
    expect(app.authToken, isEmpty);
    expect(app.columns, same(columns));
    expect(app.status, contains('Sign in again'));
  });

  test('summary authentication exceptions expire the active session', () async {
    final requested = Completer<void>();
    final app = AppState(
      signalFetchWorker: (_, __, ___) async =>
          '[{"column":0,"row":0,"signal":0,"error":"No data"}]',
      shotInfoFetchWorker: (_, __, ___) async {
        requested.complete();
        throw const ApiSignInRequiredException();
      },
    );
    await app.preferencesReady;
    addTearDown(app.dispose);
    app.setLoggedIn(true, 'expired-token');
    app.shotText = '116188';
    app.refreshDisplayedShot();
    await requested.future;
    await Future<void>.delayed(Duration.zero);
    expect(app.hasActiveSession, isFalse);
    expect(app.status, contains('Sign in again'));
  });

  test('stale summary expiry cannot invalidate a newer login', () async {
    final requested = Completer<void>();
    final reply = Completer<String>();
    final app = AppState(
      signalFetchWorker: (_, __, ___) async =>
          '[{"column":0,"row":0,"signal":0,"error":"No data"}]',
      shotInfoFetchWorker: (_, __, ___) {
        requested.complete();
        return reply.future;
      },
    );
    await app.preferencesReady;
    addTearDown(app.dispose);
    app.setLoggedIn(true, 'old-token');
    app.shotText = '116188';
    app.refreshDisplayedShot();
    await requested.future;
    app.setLoggedIn(true, 'new-token');
    reply.completeError(const ApiSignInRequiredException());
    await Future<void>.delayed(Duration.zero);
    expect(app.authToken, 'new-token');
    expect(app.hasActiveSession, isTrue);
  });
}
