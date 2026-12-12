import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:mdslens/services/toml_codec.dart';
import 'package:mdslens/services/user_data_store.dart';

void main() {
  test('concurrent windows never expose partial settings documents', () async {
    final root = await Directory.systemTemp.createTemp('mdslens-settings-');
    addTearDown(() => root.delete(recursive: true));
    final previous = UserDataStore.disableFileStorageForTests;
    UserDataStore.disableFileStorageForTests = false;
    addTearDown(() => UserDataStore.disableFileStorageForTests = previous);
    final first = UserDataStore(rootOverride: root);
    final second = UserDataStore(rootOverride: root);
    expect(await first.writeSettings({'revision': -1}), isTrue);
    final file = File('${root.path}/settings.toml');
    final writing = Future.wait([
      for (var i = 0; i < 20; i++)
        (i.isEven ? first : second).writeSettings({'revision': i}),
    ]);
    for (var i = 0; i < 50; i++) {
      final settings = decodeTomlDocument(await file.readAsString());
      expect(settings['formatVersion'], 1);
      expect(settings['revision'], isA<int>());
    }
    expect(await writing, everyElement(isTrue));
    expect((await first.readSettings())!['revision'], isA<int>());
    expect(
        root
            .listSync()
            .whereType<Directory>()
            .where((directory) => directory.path.contains('.settings-')),
        isEmpty);
  });
}
