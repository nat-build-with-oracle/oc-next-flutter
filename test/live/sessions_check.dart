// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:oc_next/door/door_client.dart';
import 'package:oc_next/door/trouble.dart';
import 'package:oc_next/state/door_store.dart';
import 'package:oc_next/state/keep.dart';
import 'package:oc_next/state/model.dart';
import 'package:oc_next/state/rooms.dart';
import 'package:oc_next/state/starting.dart';

class _Nowhere implements Keep {
  @override
  Future<String?> read(String name) async => null;
  @override
  Future<bool> write(String name, String text) async => true;
  @override
  Keep of(Uri mac) => this;
  @override
  Future<void> clear() async {}
}

/// New sessions, side jobs and rooms against a made-up Mac, never a real one: see test/door/live_check.dart.
void main() {
  final door = Platform.environment['DOOR'];
  test(
    'sessions and rooms of a made-up Mac',
    () async {
      HttpOverrides.global = null;
      final s = DoorStore(door: DoorClient(DoorClient.address(door!), 'stage'), keep: _Nowhere());
      addTearDown(s.dispose);
      await untilNews(s, () => s.isListed && s.link.state == LinkState.online, const Duration(seconds: 15));
      final crews = crewsOf(s), home = crews.firstWhere((c) => c.target.isEmpty);
      print('crews: ${[for (final c in crews) '${c.user}@${c.host}/${c.session} ${c.rows.length}']}');
      final folders = await foldersOf(s, home.target);
      print('folders: ${[for (final f in findFolders(folders, '')) f.name]}');

      // a new one, with a first task that gets there
      Folder of(String name) => folders.firstWhere((f) => f.path.endsWith('$name-oracle'));
      final a = Starting(s);
      await a.open(home, of('homekeeper'), words: 'Is the gate shut?');
      expect((a.step, a.problem), (StartStep.there, null));
      final talk = s.conversation(a.chat!);
      s.open = a.chat;
      bool isSaid() => talk.bubbles.any((b) => b.text.contains('Is the gate shut?') && b.delivery == Delivery.sent);
      for (var i = 0; i < 40 && !isSaid(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
      expect(isSaid(), isTrue, reason: '${talk.problem} ${[for (final b in talk.bubbles) '${b.text} ${b.delivery}']}');

      // one whose folder has to be trusted: no, and then yes
      final b = Starting(s);
      await b.open(home, of('night-watch'));
      expect(b.step, StartStep.trust);
      await b.drop();
      expect(b.step, StartStep.choosing);
      await b.open(home, of('night-watch'));
      await b.trust();
      expect(b.step, StartStep.there);

      // a side job, what would be lost with it, and its end
      final solis = home.rows.firstWhere((r) => r.body.cwd.endsWith('solis-oracle')), c = Starting(s);
      await c.branch(solis.id, 'Fix the gate!');
      expect(c.step, StartStep.there);
      final job = s.row(c.chat!)!;
      print('job: ${job.place} ${job.body.worktree}');
      expect(job.body.worktree, startsWith('fix-the-gate-solis-'));
      expect(c.made, job.body.worktree);
      for (final r in everybody(s).where((r) => r.body.worktree != null).toList()) {
        final told = await s.ask('/one/unsaved', query: {'id': r.id});
        print('${r.body.worktree}: ${[for (final f in factsOf(r, told)) f.words]}');
      }
      await s.ask('/one/close', body: {'id': job.id});
      await untilNews(s, () => s.row(job.id) == null, const Duration(seconds: 8));
      expect(s.row(job.id), isNull);
      await expectLater(s.ask('/one/close', body: {'id': solis.id}), throwsA(isA<DoorTrouble>()));

      // three come together, one sleeps and is woken, and they go home again
      final rooms = Rooms.of(s), who = rooms.circles.firstWhere((c) => c.id == solis.body.place).all.take(3).toList();
      final mine = {for (final r in who) r.body.session};
      expect(await rooms.gather(who, 'Lamp'), isNull);
      final lamp = rooms.meet(mine)!;
      print('room: ${lamp.id} ${lamp.name} ${[for (final r in lamp.all) '${r.name} ${r.body.pane} ${r.body.room}']}');
      expect(lamp.name, 'Lamp');
      final two = crews.firstWhere((c) => c.host != home.host).rows.first;
      print('apart: ${await rooms.gather([who.first, two], 'No')}');
      final tired = lamp.all.firstWhere((r) => r.state == ChatState.awake);
      await s.sleep(tired.id, anyway: true);
      await untilNews(s, () => rooms.meet(mine)?.asleep.isNotEmpty ?? false, const Duration(seconds: 8));
      print('asleep: ${jsonEncode([for (final r in rooms.meet(mine)!.asleep) r.name])}');
      expect(await rooms.wake(rooms.meet(mine)!), isNull);
      await untilNews(s, () => rooms.meet(mine)?.asleep.isEmpty ?? false, const Duration(seconds: 8));
      print('awake: ${rooms.meet(mine)?.id} ${rooms.meet(mine)?.name} ${rooms.meet(mine)?.all.length}');
      expect(rooms.meet(mine)?.all.length, 3);
      expect(await rooms.part(rooms.meet(mine)!), isNull);
      expect(rooms.meet(mine), isNull);
    },
    skip: door == null ? 'DOOR says which' : false,
    timeout: const Timeout(Duration(seconds: 90)),
  );
}
