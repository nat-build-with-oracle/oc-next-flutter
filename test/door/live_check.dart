// ignore_for_file: avoid_print
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:oc_next/door/door_client.dart';
import 'package:oc_next/door/herd.dart';
import 'package:oc_next/door/trouble.dart';

/// Against a made-up Mac, never a real one: `DOOR=http://127.0.0.1:47993 flutter test test/door/live_check.dart`
/// (its name does not end in _test, so that `flutter test` alone leaves it out).
void main() {
  final door = Platform.environment['DOOR'];
  test(
    'a made-up Mac',
    () async {
      HttpOverrides.global = null;
      final c = DoorClient(DoorClient.address(door!), 'stage');
      addTearDown(c.close);
      final h = await c.hello();
      expect(h.app, 'one');
      await expectLater(DoorClient(DoorClient.address(door), 'other').hello(), throwsA(isA<DoorTrouble>().having((e) => e.kind, 'kind', TroubleKind.unpaired)));
      final herd = Herd();
      herd.take(await c.live().firstWhere((n) => n.isAll));
      print(
        '${h.machine}: ${herd.bodies.length} sessions, ${herd.accounts.length} computers, ${herd.faces.length} faces, ${herd.asks.length} asks, ${herd.works.length} at work',
      );
      expect(herd.bodies, isNotEmpty);
      expect(herd.accounts, isNotEmpty);
      const id = '00000000-0000-4000-8000-000000000004';
      final before = await c.talk(id);
      await c.say(id, 'Is the gate shut? ☕️');
      var said = false;
      for (var i = 0; i < 20 && !said; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 300));
        final t = await c.talk(id, had: before.etag, after: before.messages.last.uuid);
        said = t.messages.any((m) => m.role == 'user' && m.blocks.any((b) => b.text?.contains('Is the gate shut? ☕️') ?? false));
      }
      expect(said, isTrue);
      final blocked = herd.bodies.values.firstWhere((b) => b.status == 'blocked');
      print('menu: ${(await c.menu(blocked.id))?.question}');
    },
    skip: door == null ? 'DOOR says which' : false,
    timeout: const Timeout(Duration(seconds: 40)),
  );
}
