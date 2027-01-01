import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// tool/as-desk.sh changes names in these files. A new place with the old name has to be known to it, else both apps would be one.
void main() {
  test('every place that names the app is known to the script that makes it Oracle Desk', () {
    final script = File('tool/as-desk.sh').readAsStringSync();
    final folders = [
      'android/app/src',
      'android/app/build.gradle.kts',
      'linux',
      'windows',
      'macos/Runner',
      'macos/Runner.xcodeproj',
      'ios/Runner',
      'ios/Runner.xcodeproj',
    ];
    final named = <String>[];
    for (final f in folders) {
      final all = FileSystemEntity.isFileSync(f) ? [File(f)] : Directory(f).listSync(recursive: true).whereType<File>();
      for (final file in all.where(
        (a) => !a.path.contains('ephemeral') && RegExp(r'\.(kts|xml|cc|cpp|rc|txt|xcconfig|pbxproj|xcscheme|plist)$').hasMatch(a.path),
      )) {
        final words = file.readAsStringSync();
        if (words.contains('Oracle One Flutter') || words.contains('com.buildwithoracle.ocnext.flutter')) named.add(file.path.replaceAll(r'\', '/'));
      }
    }
    expect(named, isNotEmpty);
    for (final n in named) {
      expect(script, contains(n));
    }
  });
}
