import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mdslens/app.dart';
import 'package:mdslens/models/app_state.dart';
import 'package:mdslens/services/credential_store.dart';
import 'package:mdslens/services/keyboard_shortcuts.dart';
import 'package:mdslens/services/user_data_store.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    UserDataStore.disableFileStorageForTests = true;
    SharedPreferences.setMockInitialValues({});
  });

  for (final platform in [
    TargetPlatform.macOS,
    TargetPlatform.linux,
    TargetPlatform.windows
  ]) {
    testWidgets('tab shortcuts work in Standard and Vim mode on $platform',
        (tester) async {
      final app = AppState(credentialStore: MemoryCredentialStore());
      await app.preferencesReady;
      addTearDown(app.dispose);
      await tester.pumpWidget(ChangeNotifierProvider.value(
          value: app, child: MDSLensApp(automaticUpdateChecker: (_) async {})));
      await tester.pumpAndSettle();

      Future<void> shortcut(MdsShortcutCommand command) async {
        final sequence = app.keyboardShortcuts[command]!.primary!;
        for (final stroke in sequence.strokes) {
          final modifiers = <LogicalKeyboardKey>[
            if (stroke.meta) LogicalKeyboardKey.metaLeft,
            if (stroke.control) LogicalKeyboardKey.controlLeft,
            if (stroke.shift) LogicalKeyboardKey.shiftLeft,
            if (stroke.alt) LogicalKeyboardKey.altLeft,
          ];
          for (final key in modifiers) {
            await tester.sendKeyDownEvent(key);
          }
          await tester.sendKeyEvent(stroke.key);
          for (final key in modifiers.reversed) {
            await tester.sendKeyUpEvent(key);
          }
        }
        await tester.pumpAndSettle();
      }

      app.shotFocusNode.requestFocus();
      await tester.pump();
      await shortcut(MdsShortcutCommand.newWorkspace);
      expect(app.workspaceCount, 2);
      expect(app.activeWorkspaceIndex, 1);
      app.shotText = '202';
      await shortcut(MdsShortcutCommand.previousWorkspace);
      expect(app.activeWorkspaceIndex, 0);
      app.setVimMode(true);
      await tester.pumpAndSettle();
      await shortcut(MdsShortcutCommand.nextWorkspace);
      expect(app.activeWorkspaceIndex, 1);
      expect(app.shotText, '202');
      FocusManager.instance.rootScope.descendants
          .firstWhere((node) =>
              node.context
                  ?.findAncestorWidgetOfExactType<OutlinedButton>()
                  ?.key ==
              const ValueKey('workspace-tab-0'))
          .requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(app.activeWorkspaceIndex, 0);
      await shortcut(MdsShortcutCommand.nextWorkspace);
      await shortcut(MdsShortcutCommand.closeWorkspace);
      expect(app.workspaceCount, 1);
      expect(app.activeWorkspaceIndex, 0);
      expect(tester.takeException(), isNull);
    }, variant: TargetPlatformVariant({platform}));
  }

  testWidgets('many tabs reveal the newly selected tab in a narrow window',
      (tester) async {
    tester.view.physicalSize = const Size(360, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final app = AppState(credentialStore: MemoryCredentialStore());
    await app.preferencesReady;
    addTearDown(app.dispose);
    await tester.pumpWidget(ChangeNotifierProvider.value(
        value: app, child: MDSLensApp(automaticUpdateChecker: (_) async {})));
    await tester.pumpAndSettle();
    for (var index = 0; index < 9; index++) {
      await app.addWorkspace();
      await tester.pumpAndSettle();
    }
    expect(find.byKey(const ValueKey('workspace-tab-9')).hitTestable(),
        findsOneWidget);
    app.selectWorkspace(0);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('workspace-tab-0')).hitTestable(),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
