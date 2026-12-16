import 'package:mdslens/i18n/localized_material.dart';
import 'package:provider/provider.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter/gestures.dart';
import '../models/app_state.dart';
import '../services/keyboard_shortcuts.dart';
import '../services/desktop_windows.dart';
import 'vim_focus.dart';
import 'dialogs/keyboard_safe_dialog.dart';

Future<void> requestTabClose(BuildContext context, AppState app, int index,
    {Set<int>? selected}) async {
  final ids = selected ?? {app.workspaceId(index)};
  final exiting = DesktopWindows.supported && ids.length == app.workspaceCount;
  if (exiting || ids.length > 1) {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => KeyboardSafeDialog(
        title: Text(app.tr(exiting ? 'Exit MDSLens?' : 'Close selected tabs')),
        content: Text(app.tr(exiting
            ? 'Closing all tabs will exit MDSLens. Continue?'
            : 'Close all selected tabs?')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(app.tr('Cancel'))),
          FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(app.tr(exiting ? 'Exit' : 'Close'))),
        ],
      ),
    );
    if (!context.mounted || confirmed != true) return;
  }
  if (exiting) {
    if (app.workspaceCount != ids.length ||
        !ids.containsAll(List.generate(app.workspaceCount, app.workspaceId))) {
      return;
    }
    await app.savePreferences();
    if (context.mounted) await DesktopWindows.close();
    return;
  }
  for (var i = app.workspaceCount - 1; i >= 0 && app.workspaceCount > 1; i--) {
    if (ids.contains(app.workspaceId(i))) app.closeWorkspace(i);
  }
}

class WorkspaceTabs extends StatefulWidget {
  const WorkspaceTabs({super.key});

  @override
  State<WorkspaceTabs> createState() => _WorkspaceTabsState();
}

class _WorkspaceTabsState extends State<WorkspaceTabs>
    with SingleTickerProviderStateMixin {
  final _scrollController = ScrollController();
  final _tabKeys = <int, GlobalKey>{};
  final _selected = <int>{};
  final _moveOffsets = <int, double>{};
  late final _moveController = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 180), value: 1);
  int? _shownWorkspace;

  @override
  void dispose() {
    _moveController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final activeId = app.activeWorkspaceId;
    if (_shownWorkspace != activeId) {
      _shownWorkspace = activeId;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _shownWorkspace != activeId) return;
        final target = _tabKeys[activeId]?.currentContext;
        if (target != null) {
          Scrollable.ensureVisible(target,
              alignment: 0.5, duration: const Duration(milliseconds: 150));
        }
      });
    }
    final ids = {
      for (var i = 0; i < app.workspaceCount; i++) app.workspaceId(i)
    };
    _tabKeys.removeWhere((id, _) => !ids.contains(id));
    _selected.retainAll(ids);
    void toggle(int index) => setState(() {
          final id = app.workspaceId(index);
          if (!_selected.add(id)) _selected.remove(id);
        });

    final colors = Theme.of(context).colorScheme;
    String tooltip(String label, MdsShortcutCommand command) {
      final shortcut = app.shortcutText(command);
      return shortcut.isEmpty ? app.tr(label) : '${app.tr(label)} ($shortcut)';
    }

    return Material(
      color: colors.surfaceContainerLow,
      child: Row(children: [
        Expanded(
          child: SizedBox(
            height: 56,
            child: Scrollbar(
              controller: _scrollController,
              child: ReorderableListView(
                scrollController: _scrollController,
                scrollDirection: Axis.horizontal,
                // Keep tab focus targets mounted when they are off screen.
                scrollCacheExtent:
                    ScrollCacheExtent.pixels(app.workspaceCount * 256.0),
                buildDefaultDragHandles: false,
                onReorderItem: app.moveWorkspace,
                children: [
                  for (var index = 0; index < app.workspaceCount; index++)
                    Padding(
                      key: _tabKeys.putIfAbsent(
                          app.workspaceId(index), GlobalKey.new),
                      padding: const EdgeInsets.all(4),
                      child: AnimatedBuilder(
                        animation: _moveController,
                        builder: (context, child) => Transform.translate(
                          offset: Offset(
                              (_moveOffsets[app.workspaceId(index)] ?? 0) *
                                  (1 -
                                      Curves.easeOutCubic
                                          .transform(_moveController.value)),
                              0),
                          child: child,
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          _TabDragHandle(
                            index: index,
                            child: _WorkspaceControl(
                              debugLabel: 'workspace-tab-$index',
                              onActivate: () => app.selectWorkspace(index),
                              onSelect: () => toggle(index),
                              onMove: (step) =>
                                  _moveWithKeyboard(app, index, index + step),
                              child: OutlinedButton(
                                key: ValueKey('workspace-tab-$index'),
                                style: OutlinedButton.styleFrom(
                                  backgroundColor:
                                      _selected.contains(app.workspaceId(index))
                                          ? Color.alphaBlend(
                                              colors.tertiary
                                                  .withValues(alpha: .36),
                                              index == app.activeWorkspaceIndex
                                                  ? colors.primaryContainer
                                                  : colors.surfaceContainerLow)
                                          : index == app.activeWorkspaceIndex
                                              ? colors.primaryContainer
                                              : null,
                                ),
                                onPressed: () {
                                  final keyboard = HardwareKeyboard.instance;
                                  if (keyboard.isControlPressed ||
                                      keyboard.isMetaPressed) {
                                    toggle(index);
                                  } else {
                                    app.selectWorkspace(index);
                                  }
                                },
                                child: Text(
                                    '${index + 1}: ${app.workspaceTitle(index)}'),
                              ),
                            ),
                          ),
                          if (app.workspaceCount > 1 ||
                              DesktopWindows.supported)
                            _WorkspaceControl(
                              debugLabel: 'workspace-close-$index',
                              onActivate: () =>
                                  requestTabClose(context, app, index),
                              child: IconButton(
                                key: ValueKey('workspace-close-$index'),
                                tooltip: tooltip('Close tab',
                                    MdsShortcutCommand.closeWorkspace),
                                onPressed: () =>
                                    requestTabClose(context, app, index),
                                icon: const Icon(Icons.close_rounded, size: 18),
                              ),
                            ),
                        ]),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        if (_selected.isNotEmpty)
          _WorkspaceControl(
            debugLabel: 'workspace-close-selected',
            onActivate: () => _closeSelected(app),
            child: IconButton(
              tooltip: app.tr('Close selected tabs'),
              icon: const Icon(Icons.close_fullscreen),
              onPressed: () => _closeSelected(app),
            ),
          ),
        _WorkspaceControl(
          debugLabel: 'workspace-add',
          onActivate: app.addWorkspace,
          child: IconButton(
            key: const ValueKey('workspace-add'),
            tooltip: tooltip('New tab', MdsShortcutCommand.newWorkspace),
            onPressed: app.addWorkspace,
            icon: const Icon(Icons.add_rounded),
          ),
        ),
        if (DesktopWindows.supported)
          _WorkspaceControl(
            debugLabel: 'workspace-new-window',
            onActivate: () => _openWindow(app),
            child: IconButton(
              key: const ValueKey('workspace-new-window'),
              tooltip: tooltip('New window', MdsShortcutCommand.newWindow),
              onPressed: () => _openWindow(app),
              icon: const Icon(Icons.open_in_new_rounded),
            ),
          ),
      ]),
    );
  }

  void _moveWithKeyboard(AppState app, int from, int to) {
    if (to < 0 || to >= app.workspaceCount) return;
    double? left(int id) {
      final box = _tabKeys[id]?.currentContext?.findRenderObject();
      return box is RenderBox && box.hasSize
          ? box.localToGlobal(Offset.zero).dx
          : null;
    }

    final a = app.workspaceId(from);
    final b = app.workspaceId(to);
    final ax = left(a);
    final bx = left(b);
    final width = _tabKeys[a]?.currentContext?.size?.width;
    final otherWidth = _tabKeys[b]?.currentContext?.size?.width;
    if (ax != null && bx != null && width != null && otherWidth != null) {
      setState(() {
        _moveOffsets
          ..clear()
          ..[a] = from < to ? -otherWidth : otherWidth
          ..[b] = from < to ? width : -width;
      });
    }
    app.moveWorkspace(from, to);
    _moveController.forward(from: 0);
  }

  Future<void> _closeSelected(AppState app) =>
      requestTabClose(context, app, app.activeWorkspaceIndex,
          selected: Set<int>.of(_selected));

  Future<void> _openWindow(AppState app) async {
    try {
      await DesktopWindows.open();
    } catch (error) {
      app.setStatus('Could not open window: $error');
    }
  }
}

class _TabDragHandle extends StatelessWidget {
  const _TabDragHandle({required this.index, required this.child});
  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (event) {
          if (event.buttons != kPrimaryButton) return;
          final list = SliverReorderableList.maybeOf(context);
          if (list == null) return;
          final recognizer = event.kind == PointerDeviceKind.touch
              ? DelayedMultiDragGestureRecognizer()
              : ImmediateMultiDragGestureRecognizer();
          list.startItemDragReorder(
            index: index,
            event: event,
            recognizer: recognizer
              ..gestureSettings = MediaQuery.maybeGestureSettingsOf(context),
          );
        },
        child: child,
      );
}

class _WorkspaceControl extends StatelessWidget {
  const _WorkspaceControl(
      {required this.debugLabel,
      required this.onActivate,
      this.onSelect,
      this.onMove,
      required this.child});
  final String debugLabel;
  final VoidCallback onActivate;
  final VoidCallback? onSelect;
  final ValueChanged<int>? onMove;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final vim = VimModeScope.enabled(context);
    return VimActivatable(
      onActivate: onActivate,
      onSpace: onSelect,
      child: Focus(
        debugLabel: debugLabel,
        canRequestFocus: vim,
        skipTraversal: !vim,
        descendantsAreFocusable: !vim,
        descendantsAreTraversable: !vim,
        onKeyEvent: (_, event) {
          final key = event.logicalKey;
          final keyboard = HardwareKeyboard.instance;
          if (onSelect != null &&
              key == LogicalKeyboardKey.f2 &&
              !keyboard.isControlPressed &&
              !keyboard.isMetaPressed &&
              !keyboard.isAltPressed &&
              !keyboard.isShiftPressed &&
              (event is KeyDownEvent || event is KeyRepeatEvent)) {
            if (event is KeyDownEvent) onSelect!();
            return KeyEventResult.handled;
          }
          if (event is KeyDownEvent &&
              onMove != null &&
              keyboard.isShiftPressed &&
              (keyboard.isControlPressed || keyboard.isMetaPressed) &&
              (key == LogicalKeyboardKey.arrowLeft ||
                  key == LogicalKeyboardKey.arrowRight)) {
            onMove!(key == LogicalKeyboardKey.arrowLeft ? -1 : 1);
            return KeyEventResult.handled;
          }
          if (!vim || (event is! KeyDownEvent && event is! KeyRepeatEvent)) {
            return KeyEventResult.ignored;
          }
          if (event.logicalKey != LogicalKeyboardKey.enter &&
              event.logicalKey != LogicalKeyboardKey.numpadEnter &&
              event.logicalKey != LogicalKeyboardKey.space) {
            return KeyEventResult.ignored;
          }
          if (event is KeyDownEvent && claimVimActivation(context, event)) {
            if (key == LogicalKeyboardKey.space && onSelect != null) {
              onSelect!();
            } else {
              onActivate();
            }
          }
          return KeyEventResult.handled;
        },
        child: child,
      ),
    );
  }
}
