// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:oc_next/door/door_client.dart';
import 'package:oc_next/state/canvas.dart';
import 'package:oc_next/state/door_store.dart';
import 'package:oc_next/state/keep.dart';
import 'package:oc_next/ui/canvas_pictures.dart';

import '../support/fake_store.dart' show pngTall, pngWide;

/// Against a made-up Mac, never a real one: DOOR=http://127.0.0.1:48150 flutter test test/live/canvas_check.dart
void main() {
  final door = Platform.environment['DOOR'];
  test(
    'canvases of a made-up Mac',
    () async {
      HttpOverrides.global = null;
      final c = DoorClient(DoorClient.address(door!), 'stage'), store = DoorStore(door: c, keep: MemoryKeep());
      addTearDown(store.dispose);
      Future<void> until(String what, bool Function() isSo) async {
        for (var i = 0; i < 100 && !isSo(); i++) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
        expect(isSo(), isTrue, reason: what);
        print('ok: $what');
      }

      const of = 'demo-co/river-oracle';
      await until('this Mac knows canvases', () => knowsCanvases(store));
      final all = Canvases.at(store)..look(of);
      expect(await putOnCanvas(store, of, 'gate.png', pngWide), isNull);
      await until('its head is in the news', () => canvasHead(store, of) != null);
      // (the store does not tell of news that are about canvases alone: see the report)
      await all.again(of);
      SlateRow row() => all.rows(of)!.singleWhere((r) => r.isMine);
      expect(row().things.single.versions.single.aspect, closeTo(4 / 3, 0.01));
      expect((await CanvasPictures.at(store).get(row().things.single.sum!)).take(2), [0xFF, 0xD8]);
      expect(await CanvasPictures.at(store).get(row().things.single.sum!, large: true), isNotEmpty);

      // every deed, one after the other, and how the Mac has it afterwards
      Future<void> done() async {
        await until('the Mac has it', () => all.waiting == 0 && all.trouble == null);
        await all.again(of);
      }

      all.top(row(), true);
      await done();
      expect(row().mine.top, isNotNull);
      all.say(row(), row().things.single, 'the left post', at: [0.25, 0.5], about: row().things.single.sum);
      await done();
      expect(row().said(row().things.single), isA<SlateSaid>().having((s) => s.words, 'words', 'the left post').having((s) => s.at, 'at', [0.25, 0.5]));
      final was = row();
      all.takeDown(was);
      await done();
      expect(all.rows(of), isEmpty);
      all.putBack(was);
      await done();
      expect(row().id, was.id);

      // a question: only an oracle can put one, so it is written where the made-up Mac keeps its canvases
      final pid = await Process.run('pgrep', [
        '-u',
        '${Platform.environment['UID'] ?? (await Process.run('id', ['-u'])).stdout}'.trim(),
        '-f',
        'OracleOne .*--door ${Uri.parse(door).port} ',
      ]);
      final file = File('${Directory.systemTemp.path}/oc-next-places-${'${pid.stdout}'.trim().split('\n').last}/canvases.json');
      final book = jsonDecode(file.readAsStringSync()) as Map, now = DateTime.now().millisecondsSinceEpoch, sum = was.things.single.sum;
      (book['rows'] as Map)['river-oracle/k3f7'] = {
        'id': 'k3f7', 'of': 'river-oracle', 'title': 'Poster', 'ask': 'Which one?', 'at': now, 'changed': now, //
        'things': [
          for (final l in ['a', 'b']) {'id': 'k3f7$l', 'sum': sum, 'w': 4, 'h': 3, 'title': l},
        ],
      };
      file.writeAsStringSync(jsonEncode(book));
      // (a deed makes the Mac read it again)
      all.top(row(), false);
      await done();
      SlateRow asks() => all.rows(of)!.singleWhere((r) => r.id == 'k3f7');
      expect(asks().waits, isTrue);
      expect(all.rows(of)!.first.id, 'k3f7');
      all.seen(asks());
      all.take(asks(), asks().things[1]);
      await done();
      expect(asks().took, 1);
      expect(asks().isNew, isFalse);
      all.none(asks(), 'too small');
      await done();
      expect(asks().mine.none, 'too small');
      final chats = [for (final s in store.listing(jobs: true).all.where((s) => s.look.id == of)) ...s.chats];
      var heard = false;
      for (var i = 0; i < 20 && !heard; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 300));
        for (final chat in chats) {
          heard =
              heard ||
              jsonEncode([
                for (final m in (await c.talk(chat.id)).messages)
                  for (final b in m.blocks) b.text,
              ]).contains('[canvas k3f7');
        }
      }
      print('heard in its chat: $heard');
      expect(all.isTurnedDown, isFalse);
      expect(await putOnCanvas(store, of, 'broken.png', pngTall.sublist(0, 12)), contains('cannot be read'));
    },
    skip: door == null ? 'DOOR says which' : false,
    timeout: const Timeout(Duration(seconds: 80)),
  );
}
