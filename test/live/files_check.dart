// ignore_for_file: avoid_print
import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:oc_next/door/door_client.dart';
import 'package:oc_next/door/trouble.dart';

/// Files of every size against a made-up Mac: `DOOR=http://127.0.0.1:48130 flutter test test/live/files_check.dart`
void main() {
  final door = Platform.environment['DOOR'];
  const id = '00000000-0000-4000-8000-000000000004', mb = 1 << 20;
  final skip = door == null ? 'DOOR says which' : false;
  late DoorClient c;
  late Directory folder;
  setUp(() {
    HttpOverrides.global = null;
    c = DoorClient(DoorClient.address(door!), 'stage');
    folder = Directory.systemTemp.createTempSync('films');
  });
  tearDown(() {
    c.close();
    folder.deleteSync(recursive: true);
  });

  /// another one each time: the Mac knows a file that it has a part of
  Future<File> film(int mb_) async {
    final f = File('${folder.path}/gate ${Random().nextInt(1 << 30)}.mov'), out = f.openWrite();
    for (var i = 0; i < mb_; i++) {
      out.add(Uint8List(mb)..fillRange(0, mb, i));
    }
    await out.close();
    return f;
  }

  test('a small one in one go, and the words that take it along', () async {
    final name = await c.upload(Uint8List.fromList('sun,hours\nmay,9\n'.codeUnits), 'sun hours.csv');
    print('small: $name');
    expect(name, endsWith('.csv'));
    await c.say(id, 'Look at this table', files: [name]);
  }, skip: skip);

  test('what the routes say', () async {
    final key = 'ab' * 16, q = {'key': key, 'at': '0', 'of': '10', 'name': 'x.bin', 'id': id};
    print('had: ${await c.ask('/one/piece', query: {'key': key})}');
    print('piece: ${String.fromCharCodes(await c.bytes('/one/piece', query: q, body: Uint8List(4)))}');
    print('the wrong place: ${String.fromCharCodes(await c.bytes('/one/piece', query: {...q, 'at': '8'}, body: Uint8List(2)))}');
    print('had: ${await c.ask('/one/piece', query: {'key': key})}');
    print('whole: ${String.fromCharCodes(await c.bytes('/one/piece', query: {...q, 'at': '4'}, body: Uint8List(6)))}');
  }, skip: skip);

  test('a part that is whole already is taken with an empty piece', () async {
    final q = {'key': 'cd' * 16, 'at': '0', 'of': '10', 'name': 'y.bin'};
    await c.bytes('/one/piece', query: q, body: Uint8List(4));
    final end = String.fromCharCodes(await c.bytes('/one/piece', query: {...q, 'at': '4', 'of': '4'}, body: Uint8List(0)));
    print('whole: $end');
    expect(end, contains('path'));
  }, skip: skip);

  test('words with a file that the Mac does not have: a clear no', () async {
    try {
      await c.say(id, 'Look', files: ['20270101000000-abcde-none.mov']);
      fail('it took them');
    } on DoorTrouble catch (e) {
      print('no file: $e');
      expect((e.status, e.message), (0, DoorClient.noFile));
    }
  }, skip: skip);

  test(
    'a large one in pieces, stopped in the middle, and on from there',
    () async {
      final f = await film(42), halt = Halt(), first = <double>[], then = <double>[];
      final stopped = c.carry(
        f.path,
        'gate.mov',
        chat: id,
        halt: halt,
        tells: (p) {
          first.add(p);
          if (p > 0.3) scheduleMicrotask(halt.call);
        },
      );
      await expectLater(stopped, throwsA(isA<DoorTrouble>()));
      final name = await c.carry(f.path, 'gate.mov', chat: id, tells: then.add);
      print('large: $name\n  first $first\n  then $then');
      expect(first.first, 0);
      expect(then.first, greaterThan(0.3));
      await c.say(id, 'Who came in?', files: [name], isLarge: true);
      final sent = await c.ask('/one/sent') as Map<String, dynamic>;
      final it = (sent['all'] as List).cast<Map<String, dynamic>>().firstWhere((s) => s['name'] == name);
      print('the Mac has it: $it');
      expect(it['bytes'], 42 * mb);
    },
    skip: skip,
    timeout: const Timeout(Duration(seconds: 60)),
  );
}
