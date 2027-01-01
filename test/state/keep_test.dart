import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:oc_next/state/keep.dart';

void main() {
  final studio = Uri.parse('https://studio.example.ts.net:4749'), attic = Uri.parse('https://attic.example.ts.net:4749');
  late Directory own;
  setUp(() => own = Directory.systemTemp.createTempSync('keep'));
  tearDown(() => own.deleteSync(recursive: true));

  test('each Mac finds its own words again, and never those of another', () async {
    final k = FileKeep(Directory('${own.path}/mac'));
    await k.of(studio).write('words', 'a draft');
    expect(await k.of(attic).read('words'), isNull);
    await k.of(attic).write('words', 'for the attic');
    expect(await k.of(studio).read('words'), 'a draft');
    expect(await k.of(studio.replace(port: 4751)).read('words'), isNull);
  });

  test('clear takes those of every Mac, also what one of them was just writing', () async {
    for (final k in <Keep>[FileKeep(Directory('${own.path}/mac')), MemoryKeep()]) {
      await k.of(attic).write('words', 'for the attic');
      final late = k.of(studio).write('words', 'a draft');
      await k.clear();
      await late;
      expect([await k.of(studio).read('words'), await k.of(attic).read('words')], [null, null]);
    }
  });

  test('a store that is gone writes nothing more', () async {
    final k = MemoryKeep(), lent = LentKeep(k);
    await lent.write('words', 'a draft');
    lent.isBack = true;
    await lent.write('words', 'too late');
    await lent.clear();
    expect(await k.read('words'), 'a draft');
  });

  test('what an older version kept comes along to where no backup looks, and clear leaves that folder', () async {
    Directory('${own.path}/mac').createSync();
    File('${own.path}/mac/words').writeAsStringSync('a draft');
    final folder = await keptFolder(own.path), k = FileKeep(folder);
    expect(folder.path, '${own.path}/kept/mac');
    expect(await k.read('words'), 'a draft');
    expect(Directory('${own.path}/mac').existsSync(), isFalse);
    await k.clear();
    expect(folder.existsSync(), isFalse);
    expect(folder.parent.existsSync(), isTrue);
  });

  // what only the system can show, held fast where it is written
  test('the systems are told: pictures on a Mac, no backup on an iPhone, no other account on Linux', () {
    for (final n in ['Release', 'DebugProfile']) {
      expect(File('macos/Runner/$n.entitlements').readAsStringSync(), matches(r'files\.user-selected\.read-only</key>\s*<true/>'), reason: n);
    }
    expect(File('ios/Runner/AppDelegate.swift').readAsStringSync(), allOf(contains('"kept"'), contains('isExcludedFromBackup = true')));
    expect(File('linux/runner/main.cc').readAsStringSync(), contains('umask(077);'));
  });
}
