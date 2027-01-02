import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oc_next/app.dart';
import 'package:oc_next/demo/demo_store.dart';
import 'package:oc_next/desk/desk_page.dart';
import 'package:oc_next/state/canvas.dart';
import 'package:oc_next/state/keep.dart';
import 'package:oc_next/state/missions.dart';
import 'package:oc_next/state/model.dart';
import 'package:oc_next/state/pairing.dart';
import 'package:oc_next/state/rooms.dart';
import 'package:oc_next/state/starting.dart';
import 'package:oc_next/ui/canvas_pictures.dart';
import 'package:oc_next/ui/connect_page.dart';
import 'package:oc_next/ui/home.dart';

import '../support/fake_store.dart' show pngWide;

/// Whoever reviews the app in a store has no Mac: everything here works without one, and without a network.
void main() {
  for (final isDesk in [false, true]) {
    for (final size in const [Size(390, 844), Size(1200, 800)]) {
      testWidgets('look around, ${isDesk ? 'Desk' : 'One'} at ${size.width}', (t) async {
        t.view
          ..physicalSize = size
          ..devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final vault = MemoryVault(), keep = MemoryKeep(), looks = MemoryKeep();
        await t.pumpWidget(OneApp(vault: vault, keep: keep, looks: looks, isDesk: isDesk));
        Future<void> settle() async {
          for (var i = 0; i < 8; i++) {
            await t.pump(const Duration(milliseconds: 100));
          }
        }

        await settle();
        final look = find.text('Look around without a Mac');
        await t.ensureVisible(look);
        await t.tap(look);
        await settle();
        expect(find.text('An example: nothing here is real'), findsOneWidget);
        expect(find.textContaining('River'), findsWidgets);
        final store = (isDesk ? t.widget<DeskPage>(find.byType(DeskPage)).one : t.widget<Home>(find.byType(Home))).store;
        expect(store, isA<DemoStore>());
        for (final r in [...store.listing().needs, ...store.listing().recent]) {
          store.open = r.id;
          await settle();
          expect(t.takeException(), isNull, reason: r.id);
        }
        // and back: no key was made, nothing was kept
        await t.tap(find.text('Connect a Mac'));
        await settle();
        expect(find.byType(ConnectPage), findsOneWidget);
        expect(await vault.read(), isNull);
        await t.pumpWidget(const SizedBox());
      });
    }
  }

  testWidgets('a made-up oracle answers, and says that it is made up', (t) async {
    final s = DemoStore(now: DateTime(2027, 1, 2, 9)), talk = s.conversation('solis-attic')..draft = 'Hello';
    await talk.send();
    expect(talk.draft, '');
    expect(s.row('solis-attic')!.state, ChatState.working);
    await t.pump(const Duration(seconds: 2));
    expect(talk.bubbles.last.text, contains('example'));
    expect(s.row('solis-attic')!.state, ChatState.awake);

    // Stop takes back what was on its way
    talk.say('Again');
    final n = talk.bubbles.length;
    await talk.interrupt();
    await t.pump(const Duration(seconds: 2));
    expect(talk.bubbles, hasLength(n));

    final asks = s.conversation('solis-studio');
    await asks.answer(asks.ask!, const Choose(2));
    await t.pump(const Duration(seconds: 2));
    expect(asks.ask, isNull);
    expect(asks.bubbles.last.text, contains('Blue'));
    expect(s.listing().needs.map((r) => r.id), isNot(contains('solis-studio')));
    s.dispose();
  });

  group('the Mac behind them', () {
    late DemoStore s;
    setUp(() => s = DemoStore());
    tearDown(() => s.dispose());

    test('a room is there; one can be made, and parted', () async {
      final rooms = Rooms.of(s);
      expect(rooms.all.map((r) => r.name), ['Garden']);
      final attic = rooms.circles.firstWhere((c) => c.host == 'attic');
      expect(await rooms.gather(attic.all, 'Attic'), isNull);
      expect(rooms.all.map((r) => r.name), ['Attic', 'Garden']);
      expect(await rooms.part(rooms.all.first), isNull);
      expect(rooms.all.map((r) => r.name), ['Garden']);
    });

    testWidgets('a new session and a side job open, hear their first task, and the side job is closed again', (t) async {
      final crew = crewsOf(s).first, folder = (await foldersOf(s, crew.target))[1];
      final one = Starting(s);
      await one.open(crew, folder, words: 'Good morning');
      expect((one.step, one.problem), (StartStep.there, null));
      expect(s.conversation(one.chat!).bubbles.single.text, 'Good morning');
      final job = Starting(s);
      await job.branch(one.chat!, 'Fix the gate!');
      expect(s.row(job.chat!)!.body.worktree, 'fix-the-gate');
      await s.ask('/one/close', body: {'id': job.chat});
      expect(s.row(job.chat!), isNull);
      await t.pump(const Duration(seconds: 2));
    });

    testWidgets('a mission asks, and goes on when it was answered', (t) async {
      const soul = 'demo-co/solis-oracle';
      final ask = missionsOf(s)![soul]!.ask!, to = placesOf(s, soul).firstWhere((r) => r.state != ChatState.needsYou);
      expect(MissionAnswers.of(s).say(soul, ask, ask.choices.first, to), isNull);
      expect(missionsOf(s)![soul]!.ask, isNull);
      await t.pump(const Duration(seconds: 2));
    });

    testWidgets('a canvas: one is taken, a word is said, a picture of the person lies there', (t) async {
      const soul = 'demo-co/solis-oracle';
      final all = Canvases.at(s)..look(soul);
      await t.pump();
      final row = all.rows(soul)!.first;
      expect(row.waits, isTrue);
      all
        ..take(row, row.things[1])
        ..say(row, row.things[1], 'With a cat on it');
      await t.pump();
      await all.again(soul);
      final now = all.rows(soul)!.firstWhere((r) => r.id == row.id);
      expect((now.took, now.said(now.things[1])?.words, all.waiting), (1, 'With a cat on it', 0));
      expect(canvasHead(s, soul)!.asks, isFalse);
      await t.runAsync(() async {
        expect(await putOnCanvas(s, soul, 'own.png', pngWide), isNull);
        expect(await putOnCanvas(s, soul, 'own.png', Uint8List(4)), isNotNull);
      });
      await all.again(soul);
      final own = all.rows(soul)!.firstWhere((r) => r.isMine);
      expect(await s.bytes('/one/canvas/picture', query: {'sum': own.things.single.sum!}), pngWide);
    });

    test('a large file goes along', () async {
      final talk = s.conversation('solis-attic')..addPath('film.mov', '/tmp/film.mov', 90000000, isPicture: false);
      expect(talk.files.single.isReady, isTrue);
      await talk.send();
      expect(talk.bubbles.last.files.single.name, 'film.mov');
    });
  });
}
