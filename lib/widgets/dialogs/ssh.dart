import 'dart:convert';
import 'package:mdslens/i18n/localized_material.dart';
import 'package:provider/provider.dart';
import '../../models/app_state.dart';
import '../../services/identity_file_access.dart';
import '../../services/platform_file_dialog.dart';
import '../polished_dropdown.dart';
import 'keyboard_safe_dialog.dart';
import '../vim_focus.dart';

class SshDialog extends StatelessWidget {
  const SshDialog({super.key});

  @override
  Widget build(BuildContext context) => const SizedBox();

  static void show(BuildContext context) {
    final app = context.read<AppState>();
    final hostCtrl = TextEditingController(text: app.sshHost);
    final portCtrl = TextEditingController(text: app.sshPort.toString());
    final userCtrl = TextEditingController(text: app.sshUser);
    final passCtrl = TextEditingController(text: app.sshPass);
    final keyCtrl = TextEditingController(text: app.sshIdentity);
    final hostFocus = FocusNode(debugLabel: 'ssh-host');
    final userFocus = FocusNode(debugLabel: 'ssh-user');
    final portFocus = FocusNode(debugLabel: 'ssh-port');
    final passFocus = FocusNode(debugLabel: 'ssh-password');
    final keyFocus = FocusNode(debugLabel: 'ssh-identity');
    var mode = app.sshMode;
    var testing = false;
    var result = ''; // 'ok' or error message

    Future<void> testConnection(
      void Function(void Function()) setState,
      BuildContext ctx,
    ) async {
      setState(() {
        testing = true;
        result = '';
      });
      try {
        if (hostCtrl.text.isEmpty) {
          setState(() {
            testing = false;
            result = 'Host is required';
          });
          return;
        }
        final identityFile = await IdentityFileAccess.authorize(keyCtrl.text);
        if (!ctx.mounted) return;
        if (identityFile != keyCtrl.text.trim()) {
          keyCtrl.text = identityFile;
        }
        final settingsJson = jsonEncode({
          'host': hostCtrl.text,
          'port': int.tryParse(portCtrl.text) ?? 22,
          'user': userCtrl.text,
          'password': passCtrl.text,
          'identity_file': identityFile,
          'mode': mode,
        });
        final resp = await app.testSshConnection(settingsJson);
        final json = _tryJson(resp);
        if (!ctx.mounted) return;
        if (json is Map && json['ok'] == true) {
          setState(() {
            testing = false;
            result = 'ok';
          });
        } else {
          final error = json is Map ? json['error']?.toString() ?? resp : resp;
          setState(() {
            testing = false;
            result = error;
          });
          app.reportNetworkPermissionFailure(
            error,
            retry: () => testConnection(setState, ctx),
          );
        }
      } catch (e) {
        if (!ctx.mounted) return;
        setState(() {
          testing = false;
          result = '$e';
        });
        app.reportNetworkPermissionFailure(
          e,
          retry: () => testConnection(setState, ctx),
        );
      }
    }

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => DialogResourceOwner(
        onDispose: () {
          hostCtrl.dispose();
          portCtrl.dispose();
          userCtrl.dispose();
          passCtrl.dispose();
          keyCtrl.dispose();
          hostFocus.dispose();
          userFocus.dispose();
          portFocus.dispose();
          passFocus.dispose();
          keyFocus.dispose();
        },
        child: StatefulBuilder(
          builder: (ctx, setState) {
            return KeyboardSafeDialog(
              maxWidth: 420,
              title: const Text('SSH Tunnel'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (app.sshCredentialAccessRequired)
                    OutlinedButton.icon(
                      icon: const Icon(Icons.lock_open_rounded),
                      label: const Text('Unlock saved credentials'),
                      onPressed: () async {
                        try {
                          await app.authorizeSavedCredentials(ssh: true);
                          if (!ctx.mounted) return;
                          passCtrl.text = app.sshPass;
                          setState(() => result = '');
                        } catch (failure) {
                          if (ctx.mounted) setState(() => result = '$failure');
                        }
                      },
                    ),
                  if (testing)
                    Semantics(
                      liveRegion: true,
                      label: ctx.tr('Connecting to SSH server'),
                      child: Row(
                        children: [
                          Icon(
                            Icons.vpn_lock_rounded,
                            size: 20,
                            color: Theme.of(ctx).colorScheme.primary,
                          ),
                          const SizedBox(width: 8),
                          const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          const SizedBox(width: 8),
                          const Text('Connecting...'),
                        ],
                      ),
                    ),
                  if (!testing && result == 'ok')
                    const Text(
                      'Connection OK',
                      style: TextStyle(color: Colors.green),
                    ),
                  if (!testing && result.isNotEmpty && result != 'ok')
                    SelectableText(
                      ctx.tr('Error: {value1}', {'value1': result}),
                      style: const TextStyle(fontSize: 13, color: Colors.red),
                    ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Mode',
                      style: Theme.of(ctx).textTheme.labelMedium?.copyWith(
                            color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  PolishedDropdown<int>(
                    key: const ValueKey('ssh-mode-dropdown'),
                    id: 'ssh-mode',
                    value: mode,
                    leadingIcon: Icons.route_rounded,
                    minimumMenuWidth: 260,
                    options: const [
                      PolishedDropdownOption(
                        value: 0,
                        label: 'Disabled',
                        icon: Icons.block_rounded,
                      ),
                      PolishedDropdownOption(
                        value: 1,
                        label: 'Auto (direct first)',
                        icon: Icons.alt_route_rounded,
                      ),
                      PolishedDropdownOption(
                        value: 2,
                        label: 'Always SSH',
                        icon: Icons.vpn_lock_rounded,
                      ),
                    ],
                    onChanged: (value) => setState(() => mode = value),
                  ),
                  const SizedBox(
                    key: ValueKey('ssh-mode-host-gap'),
                    height: 12,
                  ),
                  TextField(
                    key: const ValueKey('ssh-host'),
                    controller: hostCtrl,
                    focusNode: hostFocus,
                    autofocus: true,
                    readOnly: vimTextFieldReadOnly(ctx),
                    decoration: InputDecoration(
                      labelText: ctx.tr('Host'),
                      hintText: 'ssh.example.com',
                    ),
                    textInputAction: TextInputAction.next,
                    onSubmitted: (_) => focusAndShowKeyboard(ctx, userFocus),
                  ),
                  const SizedBox(
                    key: ValueKey('ssh-host-user-gap'),
                    height: 12,
                  ),
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: TextField(
                          key: const ValueKey('ssh-user'),
                          controller: userCtrl,
                          focusNode: userFocus,
                          readOnly: vimTextFieldReadOnly(ctx),
                          decoration: InputDecoration(
                            labelText: ctx.tr('User'),
                          ),
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.username],
                          onSubmitted: (_) =>
                              focusAndShowKeyboard(ctx, passFocus),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 1,
                        child: TextField(
                          key: const ValueKey('ssh-port'),
                          controller: portCtrl,
                          focusNode: portFocus,
                          readOnly: vimTextFieldReadOnly(ctx),
                          decoration: InputDecoration(
                            labelText: ctx.tr('Port'),
                          ),
                          keyboardType: TextInputType.number,
                          textInputAction: TextInputAction.next,
                          onSubmitted: (_) =>
                              focusAndShowKeyboard(ctx, passFocus),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(
                    key: ValueKey('ssh-user-password-gap'),
                    height: 12,
                  ),
                  TextField(
                    key: const ValueKey('ssh-password'),
                    controller: passCtrl,
                    focusNode: passFocus,
                    readOnly: vimTextFieldReadOnly(ctx),
                    decoration: InputDecoration(
                      labelText: ctx.tr('Password'),
                    ),
                    obscureText: true,
                    enableSuggestions: false,
                    autocorrect: false,
                    keyboardType: TextInputType.visiblePassword,
                    textInputAction: TextInputAction.done,
                    autofillHints: const [AutofillHints.password],
                    onTap: () => focusAndShowKeyboard(ctx, passFocus),
                    onSubmitted: (_) => testConnection(setState, ctx),
                  ),
                  const SizedBox(
                    key: ValueKey('ssh-password-identity-gap'),
                    height: 12,
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          key: const ValueKey('ssh-identity'),
                          controller: keyCtrl,
                          focusNode: keyFocus,
                          readOnly: vimTextFieldReadOnly(ctx),
                          decoration: InputDecoration(
                            labelText: ctx.tr('Identity File'),
                            hintText: '~/.ssh/id_ed25519',
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      OutlinedButton(
                        onPressed: () async {
                          final paths = await pickFilePathsWithFallback(
                            dialogTitle: ctx.tr('Choose identity file'),
                          );
                          if (paths != null && paths.isNotEmpty) {
                            final path = paths.first;
                            keyCtrl.text = await IdentityFileAccess.authorize(
                              path,
                              promptIfNeeded: false,
                            );
                          }
                        },
                        child: const Text('Browse'),
                      ),
                    ],
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
                OutlinedButton(
                  key: const ValueKey('ssh-dialog-test'),
                  onPressed:
                      testing ? null : () => testConnection(setState, ctx),
                  child: Text(testing ? 'Connecting...' : 'Test'),
                ),
                FilledButton(
                  onPressed: () {
                    app.setSshHost(hostCtrl.text);
                    app.setSshPort(int.tryParse(portCtrl.text) ?? 22);
                    app.setSshUser(userCtrl.text);
                    app.setSshPass(passCtrl.text);
                    app.setSshIdentity(keyCtrl.text.trim());
                    app.sshMode = mode;
                    app.setSshTestResult(result == 'ok' && mode > 0);
                    app.setStatus(
                      result == 'ok'
                          ? 'SSH test passed; tunnel will light up when used'
                          : 'SSH settings saved',
                    );
                    Navigator.pop(ctx);
                  },
                  child: const Text('Save'),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  static dynamic _tryJson(String s) {
    try {
      return jsonDecode(s);
    } catch (_) {
      return s;
    }
  }
}
