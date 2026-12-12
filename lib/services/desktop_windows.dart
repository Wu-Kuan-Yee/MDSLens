import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class DesktopWindowLaunch {
  const DesktopWindowLaunch(
      this.executable, this.arguments, this.workingDirectory);
  final String executable;
  final List<String> arguments;
  final String workingDirectory;
}

DesktopWindowLaunch desktopWindowLaunch({
  required String executable,
  required TargetPlatform platform,
  Map<String, String> environment = const {},
}) {
  final file = File(executable).absolute;
  if (platform == TargetPlatform.macOS) {
    final marker =
        '${Platform.pathSeparator}Contents${Platform.pathSeparator}MacOS${Platform.pathSeparator}';
    final index = file.path.lastIndexOf(marker);
    if (index < 0) {
      throw StateError(
          'MDSLens must run from an app bundle to open another window.');
    }
    return DesktopWindowLaunch(
        '/usr/bin/open',
        ['-n', file.path.substring(0, index), '--args', '--mdslens-new-window'],
        file.parent.path);
  }
  final appImage = environment['APPIMAGE'];
  final target = platform == TargetPlatform.linux &&
          appImage != null &&
          appImage.isNotEmpty
      ? File(appImage).absolute
      : file;
  return DesktopWindowLaunch(
      target.path, ['--mdslens-new-window'], target.parent.path);
}

class DesktopWindows {
  static Future<void> close() async {
    if (supported) {
      await ServicesBinding.instance.exitApplication(ui.AppExitType.cancelable);
    }
  }

  static bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.linux);

  static Future<void> open() async {
    if (!supported) {
      throw UnsupportedError(
          'Desktop windows are unavailable on this platform.');
    }
    final launch = desktopWindowLaunch(
        executable: Platform.resolvedExecutable,
        platform: defaultTargetPlatform,
        environment: Platform.environment);
    await Process.start(launch.executable, launch.arguments,
        workingDirectory: launch.workingDirectory,
        mode: ProcessStartMode.detached);
  }
}
