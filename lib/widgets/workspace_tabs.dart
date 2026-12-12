import 'package:mdslens/i18n/localized_material.dart';
import 'package:provider/provider.dart';
import '../models/app_state.dart';
import '../services/keyboard_shortcuts.dart';
import '../services/desktop_windows.dart';
import 'vim_focus.dart';

class WorkspaceTabs extends StatelessWidget {
  const WorkspaceTabs({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final colors = Theme.of(context).colorScheme;
    String tooltip(String label, MdsShortcutCommand command) {
      final shortcut = app.shortcutText(command);
      return shortcut.isEmpty ? app.tr(label) : '${app.tr(label)} ($shortcut)';
    }

    return Material(
      color: colors.surfaceContainerLow,
      child: Row(children: [
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              for (var index = 0; index < app.workspaceCount; index++)
                Padding(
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
                        child: Text(app.workspaceTitle(index)),
                      ),
                    ),
                    if (app.workspaceCount > 1)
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
