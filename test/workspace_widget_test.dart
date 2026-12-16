import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mdslens/app.dart';
import 'package:mdslens/models/app_state.dart';
import 'package:mdslens/services/credential_store.dart';
import 'package:mdslens/services/keyboard_shortcuts.dart';
import 'package:mdslens/services/user_data_store.dart';
import 'package:mdslens/widgets/vim_focus.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Cancelling last tab close keeps the workspace', (tester) async {
    final app = AppState();
    await app.preferencesReady;
    addTearDown(app.dispose);
    await tester.pumpWidget(ChangeNotifierProvider.value(
        value: app, child: MDSLensApp(automaticUpdateChecker: (_) async {})));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('workspace-close-0')));
    await tester.pumpAndSettle();
    expect(find.text('Exit MDSLens?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(app.workspaceCount, 1);
    expect(find.text('Exit MDSLens?'), findsNothing);
  }, variant: TargetPlatformVariant.desktop());
  testWidgets('Workspace duplication, keyboard reordering and multi-selection',
      (tester) async {
    final app = AppState();
    await app.preferencesReady;
    addTearDown(app.dispose);
    app.setVimMode(true);
    app.applyLayoutColumns([
      [
        {'title': 'Original'}
      ]
    ]);
    final original = app.activeWorkspaceId;
    app.duplicateWorkspace();
    final duplicate = app.activeWorkspaceId;
    expect(duplicate, isNot(original));
    expect(app.columns.single.single['title'], 'Original');
    expect(app.plots, hasLength(1));
    app.columns.single.single['title'] = 'Copy';
    app.selectWorkspace(0);
    expect(app.columns.single.single['title'], 'Original');
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: app,
      child: MDSLensApp(automaticUpdateChecker: (_) async {}),
    ));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyG);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyG);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(app.workspaceId(0), duplicate);
    expect(app.activeWorkspaceId, original);
    app.duplicateWorkspace();
    final survivor = app.activeWorkspaceId;
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyG);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyG);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    await tester.tap(find.byTooltip('Close selected tabs'));
    await tester.pumpAndSettle();
    expect(app.workspaceCount, 3);
    await tester.tap(find.widgetWithText(FilledButton, 'Close'));
    await tester.pumpAndSettle();
    expect(app.workspaceCount, 1);
    expect(app.activeWorkspaceId, survivor);
    app.duplicateWorkspace();
    final last = app.activeWorkspaceId;
    await tester.pumpAndSettle();
    final firstTab = find.byKey(const ValueKey('workspace-tab-0'));
    final lastTab = find.byKey(const ValueKey('workspace-tab-1'));
    final drag = await tester.startGesture(tester.getCenter(firstTab),
        kind: PointerDeviceKind.mouse);
    final distance =
        tester.getRect(lastTab).right - tester.getCenter(firstTab).dx + 100;
    for (var step = 0; step < 20; step++) {
      await drag.moveBy(Offset(distance / 20, 0));
      await tester.pump(const Duration(milliseconds: 24));
    }
    await drag.up();
    await tester.pumpAndSettle();
    expect(app.workspaceId(0), last);
  });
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
          .firstWhere((node) => node.debugLabel == 'workspace-tab-0')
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

  testWidgets('Vim tab creation activates once per physical Enter',
      (tester) async {
    final app = AppState(
      credentialStore: MemoryCredentialStore(),
      signalFetchWorker: (_, __, ___) async => '[]',
      latestShotWorker: (_, __, ___) async => {'shot': 200},
    );
    await app.preferencesReady;
    addTearDown(app.dispose);
    app.setLoggedIn(true, 'test-token');
    app.setVimMode(true);
    await tester.pumpWidget(ChangeNotifierProvider.value(
        value: app, child: MDSLensApp(automaticUpdateChecker: (_) async {})));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyG);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyG);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'workspace-tab-0');
    await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'workspace-close-0');
    await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'workspace-add');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(app.workspaceCount, 2);
    expect(app.workspaceTitle(1), '200');
    expect(tester.takeException(), isNull);
  },
      variant: TargetPlatformVariant({
        TargetPlatform.macOS,
        TargetPlatform.windows,
        TargetPlatform.linux
      }));

  for (final width in [360.0, 1440.0]) {
    testWidgets('Vim root and column edges follow logical rows at width $width',
        (tester) async {
      tester.view.physicalSize = Size(width, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final app = AppState(credentialStore: MemoryCredentialStore());
      await app.preferencesReady;
      addTearDown(app.dispose);
      app.applyLayoutList([10, 11, 10, 8]);
      app.setVimMode(true);
      await tester.pumpWidget(ChangeNotifierProvider.value(
          value: app, child: MDSLensApp(automaticUpdateChecker: (_) async {})));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyG);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyG);
      await tester.pumpAndSettle();
      expect(
          FocusManager.instance.primaryFocus?.context
              ?.findAncestorWidgetOfExactType<VimPageScope>()
              ?.pageId,
          'workspace-tabs');
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyG);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      int? column() => FocusManager.instance.primaryFocus?.context
          ?.findAncestorWidgetOfExactType<VimPlotFocus>()
          ?.column;
      expect(column(), 0);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
      await tester.pump();
      expect(column(), 1);
      Future<void> edge(LogicalKeyboardKey key, {bool shift = false}) async {
        if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(key);
        if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.pumpAndSettle();
        final ring =
            tester.getRect(find.byKey(const ValueKey('vim-focus-ring')));
        expect(ring.left, greaterThanOrEqualTo(1));
        expect(ring.right, lessThanOrEqualTo(width - 1));
      }

      await edge(LogicalKeyboardKey.digit4, shift: true);
      expect(column(), 3);
      await edge(LogicalKeyboardKey.digit6, shift: true);
      expect(column(), 0);
      await edge(LogicalKeyboardKey.digit4, shift: true);
      expect(column(), 3);
      await edge(LogicalKeyboardKey.digit0);
      expect(column(), 0);
    });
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
