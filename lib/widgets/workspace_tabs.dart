import 'package:mdslens/i18n/localized_material.dart';
import 'package:provider/provider.dart';
import '../models/app_state.dart';
import 'vim_focus.dart';

class WorkspaceTabs extends StatelessWidget {
  const WorkspaceTabs({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final colors = Theme.of(context).colorScheme;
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
                        tooltip: context.tr('Close tab'),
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
          tooltip: context.tr('New tab'),
          onPressed: app.addWorkspace,
          icon: const Icon(Icons.add_rounded),
        ),
      ]),
    );
  }
}
