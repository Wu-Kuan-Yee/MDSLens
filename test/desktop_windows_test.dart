import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mdslens/services/desktop_windows.dart';

void main() {
  test('macOS opens another instance of the existing app bundle', () {
    final launch = desktopWindowLaunch(
      executable: '/Applications/MDSLens.app/Contents/MacOS/MDSLens',
      platform: TargetPlatform.macOS,
    );
    expect(launch.executable, '/usr/bin/open');
    expect(launch.arguments,
        ['-n', '/Applications/MDSLens.app', '--args', '--mdslens-new-window']);
  });
  test('Linux AppImage opens the persistent image rather than its mount', () {
    final launch = desktopWindowLaunch(
      executable: '/tmp/.mount_MDSLens/usr/bin/mdslens',
      platform: TargetPlatform.linux,
      environment: {'APPIMAGE': '/opt/MDSLens.AppImage'},
    );
    expect(launch.executable, '/opt/MDSLens.AppImage');
    expect(launch.workingDirectory, '/opt');
  });
  test('portable launch uses argument arrays and executable directory', () {
    final launch = desktopWindowLaunch(
      executable: '/opt/MDS Lens/mdslens',
      platform: TargetPlatform.linux,
    );
    expect(launch.executable, '/opt/MDS Lens/mdslens');
    expect(launch.workingDirectory, '/opt/MDS Lens');
    expect(launch.arguments, ['--mdslens-new-window']);
  });
}
