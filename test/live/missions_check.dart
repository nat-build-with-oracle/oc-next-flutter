// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:oc_next/door/door_client.dart';
import 'package:oc_next/state/door_store.dart';
import 'package:oc_next/state/keep.dart';
import 'package:oc_next/state/missions.dart';
import 'package:oc_next/state/model.dart';

/// Against a made-up Mac, never a real one: see test/door/live_check.dart.
void main() {
  final door = Platform.environment['DOOR'];
  test(
    'the mission of Solis, and an answer to it',
    () async {
      HttpOverrides.global = null;
      final s = DoorStore(door: DoorClient(DoorClient.address(door!), 'stage'), keep: MemoryKeep());
      addTearDown(s.dispose);
      Future<void> until(String what, bool Function() so) async {
        for (var i = 0; i < 100 && !so(); i++) {
          await Future<void>.delayed(const Duration(milliseconds: 200));
        }
        expect(so(), isTrue, reason: what);
      }

      // (the Mac reads the file of an oracle only once it has looked at its computer)
      await until('a mission', () => missionsOf(s)?.isNotEmpty ?? false);
      print(const JsonEncoder.withIndent(' ').convert(s.told('missions')));
      print('old: ${jsonEncode(s.told('oldMissions'))}');
      final MapEntry(key: soul, value: m) = missionsOf(s)!.entries.single;
      expect((m.done, m.milestones.length, m.current!.state), (2, 4, MissionState.now));
      expect(m.milestones[2].steps.first.proof.map((p) => (p.link != null, p.code != null)), [(true, false), (false, true)]);
      expect(m.milestones.first.told!.ended, isNotNull);

      final places = placesOf(s, soul);
      print('$soul: ${[for (final r in places) '${r.place} ${r.state.name} ${whyNotTo(s, r)}']}');
      final to = places.firstWhere((r) => whyNotTo(s, r) == null), c = s.conversation(to.id)..draft = 'half a sen';
      final all = MissionAnswers.of(s);
      expect(all.say(soul, m.ask!, m.ask!.choices.first, to), isNull);
      expect(c.draft, 'half a sen');
      await until('the answer is there', () => all.to(soul, m.ask!)?.delivery == Delivery.sent);
      // and then it stands in the transcript, once, in the place of ours
      await until('the transcript has it', () => c.bubbles.any((b) => !b.id.startsWith('mine-') && b.text.contains('[mission]')));
      expect(c.bubbles.where((b) => b.text.contains('[mission]')), hasLength(1));
      expect(all.to(soul, m.ask!)?.delivery, Delivery.sent);
      print(c.bubbles.last.text);

      // another run of the app reads in the chat that it was answered
      final again = DoorStore(door: DoorClient(DoorClient.address(door), 'stage'), keep: MemoryKeep());
      addTearDown(again.dispose);
      await until('the mission again', () => missionsOf(again)?.isNotEmpty ?? false);
      again.open = to.id;
      await until('the answer is found', () => MissionAnswers.of(again).to(soul, m.ask!)?.delivery == Delivery.sent);
    },
    skip: door == null ? 'DOOR says which' : false,
    timeout: const Timeout(Duration(seconds: 60)),
  );
}
