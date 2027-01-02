import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:oc_next/purr/purr_door.dart';
import 'package:oc_next/state/door_store.dart';
import 'package:oc_next/state/keep.dart';
import 'package:oc_next/state/model.dart';

/// Against a real purrclaws server, only reading: PURR=https://HOST:PORT [PURR_KEY=…] flutter test test/live/purr_check.dart
void main() {
  final at = Platform.environment['PURR'];
  test('the list and a chat of a real server', skip: at == null, () async {
    HttpOverrides.global = null;
    final keep = MemoryKeep(),
        s = DoorStore(
          door: PurrDoor(Uri.parse(at!), Platform.environment['PURR_KEY'] ?? '', keep: keep),
          keep: keep,
        );
    Future<void> until(bool Function() f) async {
      for (var i = 0; i < 150 && !f(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      expect(f(), isTrue);
    }

    await until(() => s.link.state == LinkState.online && s.mac != null);
    await Future<void>.delayed(const Duration(seconds: 2));
    final all = s.listing(jobs: true), rows = [for (final o in all.all) ...o.chats];
    // (counts alone: what people say there is nobody's business)
    stdout.writeln(
      '${s.mac!.machine} ${s.mac!.version}: hosts ${s.hosts.length}, cats ${all.all.length}, chats ${rows.length}, recent ${all.recent.length}, '
      'with a picture ${all.all.where((o) => o.look.picture != null).length}, unread ${rows.where((r) => r.isUnread).length}',
    );
    final one = rows.firstWhere((r) => !r.id.startsWith('new:')).id;
    s.open = one;
    await until(() => !s.conversation(one).isLoading);
    expect(s.conversation(one).problem, isNull);
    expect(s.conversation(one).bubbles, isNotEmpty);
    stdout.writeln('the first chat has ${s.conversation(one).bubbles.length} bubbles');
    s.dispose();
  });
}
