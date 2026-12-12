import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'toml_codec.dart';

/// Private persistence owned by this application.
///
/// Desktop builds use ~/.mdslens and never read the legacy ~/.mdsscope
/// or ~/.config/mdsscope trees. Sandboxed mobile platforms use an equally isolated
/// .mdslens directory below their application-support container.
class UserDataStore {
  UserDataStore({Directory? rootOverride}) : _rootOverride = rootOverride;

  static bool disableFileStorageForTests = false;
  static const _directoryChannel = MethodChannel('mdslens/user_data');

  final Directory? _rootOverride;
  Future<void> _writeTail = Future<void>.value();

  Future<Directory?> rootDirectory() async {
    if (_rootOverride != null) return _rootOverride;
    if (disableFileStorageForTests) return null;
    if (kIsWeb) return null;
    try {
      if (Platform.isWindows || Platform.isMacOS || Platform.isLinux) {
        final home = Platform.isWindows
            ? Platform.environment['USERPROFILE']
            : Platform.environment['HOME'];
        if (home == null || home.trim().isEmpty) return null;
        return Directory(_join(home, '.mdslens'));
      }
      final support = await _directoryChannel.invokeMethod<String>(
        'supportDirectory',
      );
      if (support == null || support.trim().isEmpty) return null;
      return Directory(_join(support, '.mdslens'));
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>?> readSettings() async {
    final root = await rootDirectory();
    if (root == null) return null;
    try {
      await _prepareDirectories(root);
      final file = File(_join(root.path, 'settings.toml'));
      if (await file.exists()) {
        final decoded = decodeTomlDocument(await file.readAsString());
        await _removeMigratedLegacySettings(root);
        return decoded;
      }
      final legacy = File(_join(root.path, 'settings.json'));
      if (!await legacy.exists()) return <String, dynamic>{};
      final decoded = jsonDecode(await legacy.readAsString());
      if (decoded is! Map) return <String, dynamic>{};
      final migrated = _migrateLegacyJsonSettings(decoded);
      if (await writeSettings(migrated)) {
        // Delete only after the replacement document can be parsed again.
        // A failed or partial migration always leaves the legacy file intact.
        final replacement = File(_join(root.path, 'settings.toml'));
        decodeTomlDocument(await replacement.readAsString());
        await _removeMigratedLegacySettings(root);
      }
      return migrated;
    } catch (_) {
      return <String, dynamic>{};
    }
  }

  Future<Directory?> configurationDirectory() async {
    final root = await rootDirectory();
    if (root == null) return null;
    try {
      await _prepareDirectories(root);
      return Directory(_join(root.path, 'configurations'));
    } catch (_) {
      return null;
    }
  }

  Future<Directory?> languageDirectory() async {
    final root = await rootDirectory();
    if (root == null) return null;
    try {
      await _prepareDirectories(root);
      return Directory(_join(root.path, 'languages'));
    } catch (_) {
      return null;
    }
  }

  Future<bool> writeSettings(Map<String, dynamic> settings) {
    // A number of widget tests intentionally use a temporary root override
    // while the platform-backed store is disabled.  Those tests call the
    // fire-and-forget preference setters just like the UI does.  Complete
    // this small test-only path synchronously so a test teardown cannot race
    // a late settings write and recreate the directory it is deleting.
    if (disableFileStorageForTests && _rootOverride != null) {
      try {
        final root = _rootOverride;
        _prepareDirectoriesSync(root);
        final file = File(_join(root.path, 'settings.toml'));
        final temporary = File('${file.path}.tmp');
        temporary.writeAsStringSync(
          encodeTomlDocument({'formatVersion': 1, ...settings}),
          flush: true,
        );
        if (file.existsSync()) file.deleteSync();
        temporary.renameSync(file.path);
        return Future<bool>.value(true);
      } catch (_) {
        return Future<bool>.value(false);
      }
    }
    final completer = Completer<bool>();
    _writeTail = _writeTail.then((_) async {
      final root = await rootDirectory();
      if (root == null) {
        completer.complete(false);
        return;
      }
      RandomAccessFile? lock;
      Directory? staging;
      try {
        await _prepareDirectories(root);
        lock = await File(_join(root.path, 'settings.lock'))
            .open(mode: FileMode.append);
        await lock.lock(FileLock.blockingExclusive);
        final file = File(_join(root.path, 'settings.toml'));
        staging = await root.createTemp('.settings-');
        final temporary = File(_join(staging.path, 'settings.toml'));
        await temporary.writeAsString(
          encodeTomlDocument({'formatVersion': 1, ...settings}),
          flush: true,
        );
        // rename replaces the destination atomically; deleting it first leaves
        // other windows a gap in which they can read an empty settings store.
        await temporary.rename(file.path);
        completer.complete(true);
      } catch (error) {
        assert(() {
          debugPrint('Settings write failed: $error');
          return true;
        }());
        completer.complete(false);
      } finally {
        // Cleanup errors must not poison the serialization chain and prevent
        // every later settings save in this window from running.
        try {
          await lock?.close();
        } catch (_) {}
        try {
          if (staging != null && await staging.exists()) {
            await staging.delete(recursive: true);
          }
        } catch (_) {}
      }
    });
    return completer.future;
  }

  Future<void> _prepareDirectories(Directory root) async {
    await root.create(recursive: true);
    await Directory(_join(root.path, 'configurations')).create(recursive: true);
    await Directory(_join(root.path, 'cache')).create(recursive: true);
    await Directory(_join(root.path, 'languages')).create(recursive: true);
  }

  void _prepareDirectoriesSync(Directory root) {
    root.createSync(recursive: true);
    Directory(_join(root.path, 'configurations')).createSync(recursive: true);
    Directory(_join(root.path, 'cache')).createSync(recursive: true);
    Directory(_join(root.path, 'languages')).createSync(recursive: true);
  }

  Future<void> _removeMigratedLegacySettings(Directory root) async {
    final legacy = File(_join(root.path, 'settings.json'));
    if (await legacy.exists()) await legacy.delete();
  }

  static String _join(String parent, String child) {
    final separator = Platform.pathSeparator;
    return parent.endsWith(separator)
        ? '$parent$child'
        : '$parent$separator$child';
  }
}

Map<String, dynamic> _migrateLegacyJsonSettings(Map<dynamic, dynamic> source) {
  final migrated = <String, dynamic>{
    for (final entry in source.entries) entry.key.toString(): entry.value,
  };
  for (final key in const [
    'keyboardShortcuts',
    'webBookmarks',
    'shotHistory',
    'recentConfigurations',
    'sourceIndexMemory',
  ]) {
    final value = migrated[key];
    if (value is! String || value.isEmpty) continue;
    try {
      migrated[key] = jsonDecode(value);
    } catch (_) {}
  }
  final lastConfiguration = migrated.remove('lastConfigJson');
  if (lastConfiguration is String && lastConfiguration.isNotEmpty) {
    try {
      migrated['lastConfiguration'] = jsonDecode(lastConfiguration);
    } catch (_) {}
  } else if (lastConfiguration is Map) {
    migrated['lastConfiguration'] = lastConfiguration;
  }
  return migrated;
}
