import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mdslens/models/app_state.dart';
import 'package:mdslens/services/user_data_store.dart';

void main() {
  setUp(() {
    UserDataStore.disableFileStorageForTests = true;
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
  });

  test('switching tabs discards a configuration picker result', () async {
    final selection = Completer<ConfigOpenSelection?>();
    final app = AppState(configOpenPicker: () => selection.future);
    await app.preferencesReady;
    addTearDown(app.dispose);
    await app.addWorkspace();
    app.shotText = '201';
    app.selectWorkspace(0);
    final opening = app.openFile();
    app.selectWorkspace(1);
    selection.complete(
        const ConfigOpenSelection(name: 'old.toml', path: '/unused/old.toml'));
    await opening;
    expect(app.shotText, '201');
    expect(app.status, isNot(contains('Open error')));
  });

  test('restore all settings discards every inactive workspace', () async {
    final app = AppState();
    await app.preferencesReady;
    addTearDown(app.dispose);
    app.shotText = '200';
    await app.addWorkspace();
    await app.restoreAllDefaults();
    expect(app.workspaceCount, 1);
    expect(app.activeWorkspaceIndex, 0);
    expect(app.shotText, isEmpty);
  });

  test('tabs retain independent configurations, views, drafts and selections',
      () async {
    final app = AppState(signalFetchWorker: (_, __, ___) async => '[]');
    await app.preferencesReady;
    addTearDown(app.dispose);
    app.shotText = '116188';
    app.applyLayoutList([2, 3]);
    app.plots.first.setViewRange(1, 2, 3, 4);
    final plot = app.plots.first;
    app.selectPanel(1, 2);
    app.dataMode = 2;
    final originalColumns = app.columns;
    await app.addWorkspace();
    expect(app.workspaceCount, 2);
    expect(app.activeWorkspaceIndex, 1);
    app.shotText = '164702';
    app.applyLayoutList([1]);
    app.selectWorkspace(0);
    expect(app.columns, same(originalColumns));
    expect(app.plots.first, same(plot));
    expect(app.plots.first.viewMinX, 1);
    expect(app.shotCtrl.text, '116188');
    expect(app.selectedCol, 1);
    expect(app.selectedRow, 2);
    expect(app.dataMode, 2);
    app.selectWorkspace(1);
    expect(app.shotText, '164702');
    expect(app.columns.single.length, 1);
    app.closeWorkspace(0);
    expect(app.activeWorkspaceIndex, 0);
    expect(app.shotText, '164702');
  });

  test('late latest-shot response cannot change a different tab', () async {
    final result = Completer<dynamic>();
    final app = AppState(
      signalFetchWorker: (_, __, ___) async => '[]',
      latestShotWorker: (_, __, ___) => result.future,
    );
    await app.preferencesReady;
    addTearDown(app.dispose);
    await app.addWorkspace();
    app.shotText = '200';
    app.selectWorkspace(0);
    app.setLoggedIn(true, 'token');
    final request = app.fetchLatestShot();
    app.selectWorkspace(1);
    result.complete(300);
    await request;
    expect(app.shotText, '200');
    expect(app.hasActiveSession, isTrue);
    app.closeWorkspace(1);
    expect(app.workspaceCount, 1);
    expect(app.activeWorkspaceIndex, 0);
  });
}
