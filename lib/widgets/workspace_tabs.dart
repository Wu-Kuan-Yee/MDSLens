import 'package:mdslens/i18n/localized_material.dart';
import 'package:provider/provider.dart';
import '../models/app_state.dart';
import '../services/keyboard_shortcuts.dart';
import '../services/desktop_windows.dart';
import 'vim_focus.dart';

class WorkspaceTabs extends StatefulWidget {
  const WorkspaceTabs({super.key});

  @override
  State<WorkspaceTabs> createState() => _WorkspaceTabsState();
}

class _WorkspaceTabsState extends State<WorkspaceTabs> {
  final _scrollController = ScrollController();
  final _tabKeys = <int, GlobalKey>{};
  int? _shownWorkspace;

  @override
  void dispose() {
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
    final colors = Theme.of(context).colorScheme;
    String tooltip(String label, MdsShortcutCommand command) {
      final shortcut = app.shortcutText(command);
      return shortcut.isEmpty ? app.tr(label) : '${app.tr(label)} ($shortcut)';
    }

    return Material(
      color: colors.surfaceContainerLow,
      child: Row(children: [
        Expanded(
          child: Scrollbar(
            controller: _scrollController,
            child: SingleChildScrollView(
              controller: _scrollController,
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (var index = 0; index < app.workspaceCount; index++)
                  Padding(
                    key: _tabKeys.putIfAbsent(
                        app.workspaceId(index), GlobalKey.new),
                    padding: const EdgeInsets.all(4),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      VimActivatable(
                        onActivate: () => app.selectWorkspace(index),
                        child: OutlinedButton(
                          key: ValueKey('workspace-tab-$index'),
                          style: OutlinedButton.styleFrom(
                            backgroundColor: index == app.activeWorkspaceIndex
                                ? colors.primaryContainer
                                : null,
                          ),
                          onPressed: () => app.selectWorkspace(index),
                          child: Text(
                              '${index + 1}: ${app.workspaceTitle(index)}'),
                        ),
                      ),
                      if (app.workspaceCount > 1 || DesktopWindows.supported)
                        IconButton(
                          key: ValueKey('workspace-close-$index'),
                          tooltip: tooltip(
                              'Close tab', MdsShortcutCommand.closeWorkspace),
                          onPressed: () => app.closeWorkspace(index),
                          icon: const Icon(Icons.close_rounded, size: 18),
                        ),
                    ]),
                  ),
              ]),
            ),
          ),
        ),
        IconButton(
          key: const ValueKey('workspace-add'),
          tooltip: tooltip('New tab', MdsShortcutCommand.newWorkspace),
          onPressed: app.addWorkspace,
          icon: const Icon(Icons.add_rounded),
        ),
        if (DesktopWindows.supported)
          IconButton(
            key: const ValueKey('workspace-new-window'),
            tooltip: tooltip('New window', MdsShortcutCommand.newWindow),
            onPressed: () async {
              try {
                await DesktopWindows.open();
              } catch (error) {
                app.setStatus('Could not open window: $error');
              }
            },
            icon: const Icon(Icons.open_in_new_rounded),
          ),
      ]),
    );
  }
}
