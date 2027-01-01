import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oc_next/door/trouble.dart';
import 'package:oc_next/state/model.dart';
import 'package:oc_next/ui/face.dart';
import 'package:oc_next/ui/parts.dart';
import 'package:oc_next/ui/theme.dart';
import 'package:oc_next/words.dart';

import '../support/fake_store.dart';

Widget page(Widget child, {Brightness by = Brightness.light, bool isStill = false, double words = 1, bool ticks = true}) => MaterialApp(
  theme: appTheme(by),
  home: Builder(
    builder: (context) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: isStill, textScaler: TextScaler.linear(words)),
      child: TickerMode(
        enabled: ticks,
        child: Scaffold(body: Center(child: child)),
      ),
    ),
  ),
);

double turn(WidgetTester tester) {
  final m = tester.widget<Transform>(find.descendant(of: find.byType(SpinArc), matching: find.byType(Transform))).transform;
  return m.entry(1, 0);
}

Future<bool> turns(WidgetTester tester) async {
  final before = turn(tester);
  await tester.pump(const Duration(milliseconds: 200));
  return turn(tester) != before;
}

void main() {
  setUp(() => lang = Lang.en);

  group('colours', () {
    test('words can be read on every ground they stand on, by day and at night', () {
      for (final t in [T.light, T.dark, T.light.lifted, T.dark.lifted, T.light.clear, T.dark.clear]) {
        for (final ground in [t.page, t.side, t.card, t.sheet]) {
          for (final ink in [t.text, t.text2, t.accentText, t.needs, t.danger, t.success]) {
            expect(contrast(ink, ground), greaterThanOrEqualTo(4.5), reason: '$ink on $ground, dark ${t.isDark}');
          }
        }
        expect(contrast(t.onInk, t.text), greaterThan(4.5));
      }
    });

    test('an oracle keeps its colour, and words on it can be read', () {
      const all = [0xFFC9A227, 0xFF3F8F6B, 0xFF4A6FD0, 0xFFB5702A, 0xFF8A4F9D, 0xFFB23A48, 0xFF2F7F8E, 0xFF6B7A2F, 0xFFC2577A, 0xFF5B6472];
      for (final t in [T.light, T.dark]) {
        for (final c in all) {
          final tint = t.tint(c);
          expect(contrast(tint.onFill, tint.fill), greaterThanOrEqualTo(4.5), reason: '${c.toRadixString(16)} filled');
          expect(contrast(t.text, tint.bubble), greaterThanOrEqualTo(4.5), reason: '${c.toRadixString(16)} bubble');
          expect(contrast(tint.name, t.isDark ? t.page : t.side), greaterThanOrEqualTo(4.5), reason: '${c.toRadixString(16)} name');
        }
      }
      // the yellow one stays yellow
      expect(T.light.tint(0xFFC9A227).fill, const Color(0xFFC9A227));
      expect(T.light.tint(0xFFC9A227).onFill, const Color(0xFF101410));
    });

    testWidgets('a page over the chat is a step lighter at night', (tester) async {
      late T outside, inside;
      await tester.pumpWidget(
        page(
          by: Brightness.dark,
          Builder(
            builder: (c) {
              outside = T.of(c);
              return Lifted(
                child: Builder(
                  builder: (c) {
                    inside = T.of(c);
                    return const SizedBox();
                  },
                ),
              );
            },
          ),
        ),
      );
      expect(outside.side, const Color(0xFF0E0E0E));
      expect(inside.side, const Color(0xFF181818));
    });
  });

  group('words', () {
    testWidgets('a line of Thai is taller, and all words follow the text size of the system', (tester) async {
      Future<Size> size(String s, double words) async {
        await tester.pumpWidget(page(Txt(s, Role.chat), words: words));
        return tester.getSize(find.text(s));
      }

      expect((await size('Hello', 1)).height, 23);
      expect((await size('น้ำที่นี่', 1)).height, 28);
      expect((await size('Hello', 2)).height, 46);
    });
  });

  group('a face', () {
    testWidgets('a picture that cannot be read gives way to the letters', (tester) async {
      const broken = [1, 2, 3];
      await tester.runAsync(() async {
        await tester.pumpWidget(page(Face(SoulLook(id: 'x', name: 'River', color: 0xFF2F7F8E, letters: 'Ri', picture: Uint8List.fromList(broken)))));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pump();
      expect(find.text('Ri'), findsOneWidget);
      await tester.pumpWidget(page(Face(river, key: const ValueKey('good'))));
      expect(find.text('Ri'), findsNothing);
    });

    testWidgets('it says who it is and how it is', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(page(const Face(solis, state: ChatState.needsYou)));
      expect(find.bySemanticsLabel('Solis, waiting for you'), findsOneWidget);
      expect(find.byKey(const ValueKey('waits')), findsOneWidget);
      lang = Lang.th;
      await tester.pumpWidget(page(const Face(solis, state: ChatState.working, isSilent: true)));
      expect(find.bySemanticsLabel('Solis, กำลังทำ, เครื่องไม่ตอบ'), findsOneWidget);
      expect(find.byKey(const ValueKey('waits')), findsNothing);
      handle.dispose();
    });

    testWidgets('only one that works has a ring, and it turns', (tester) async {
      for (final s in [null, ...ChatState.values.where((s) => s != ChatState.working)]) {
        await tester.pumpWidget(page(Face(solis, state: s)));
        expect(find.byType(SpinArc), findsNothing, reason: '$s');
      }
      await tester.pumpWidget(page(const Face(solis, state: ChatState.working)));
      expect(await turns(tester), isTrue);
    });

    testWidgets('the ring stands still with less motion, out of sight and for a silent computer', (tester) async {
      const works = Face(solis, state: ChatState.working);
      await tester.pumpWidget(page(works));
      expect(await turns(tester), isTrue);
      await tester.pumpWidget(page(works, isStill: true));
      expect(await turns(tester), isFalse);
      await tester.pumpWidget(page(works, ticks: false));
      expect(await turns(tester), isFalse);
      await tester.pumpWidget(page(const Face(solis, state: ChatState.working, isSilent: true)));
      expect(await turns(tester), isFalse);
      await tester.pumpWidget(page(works));
      expect(await turns(tester), isTrue);
    });

    testWidgets('no ring turns while another app is in front', (tester) async {
      await tester.pumpWidget(page(const Face(solis, state: ChatState.working)));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      expect(await turns(tester), isFalse);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      expect(await turns(tester), isTrue);
    });

    testWidgets('the ring rests when nobody has touched anything for half a minute, and goes on with a touch, the mouse or a key', (tester) async {
      await tester.pumpWidget(page(const Face(solis, state: ChatState.working)));
      await tester.pump(const Duration(seconds: 20));
      expect(await turns(tester), isTrue);
      Future<void> rests() async {
        await tester.pump(const Duration(seconds: 31));
        expect(await turns(tester), isFalse);
        expect(tester.binding.hasScheduledFrame, isFalse);
      }

      await rests();
      await tester.tapAt(const Offset(5, 5));
      expect(await turns(tester), isTrue);
      await rests();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      expect(await turns(tester), isTrue);
      await rests();
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(5, 5));
      await mouse.moveTo(const Offset(50, 50));
      expect(await turns(tester), isTrue);
      await mouse.removePointer();
    });

    testWidgets('the ring is painted once and then only turned', (tester) async {
      await tester.pumpWidget(page(const Face(solis, state: ChatState.working)));
      await tester.pump(const Duration(milliseconds: 100));
      final painted = <RenderObject>[];
      debugProfilePaintsEnabled = false;
      debugOnProfilePaint = painted.add;
      try {
        expect(await turns(tester), isTrue);
      } finally {
        debugOnProfilePaint = null;
      }
      expect(painted, isNotEmpty);
      expect(painted.whereType<RenderCustomPaint>(), isEmpty);
      expect(painted.whereType<RenderParagraph>(), isEmpty);
    });
  });

  group('what one can press', () {
    testWidgets('a finger gets 44 everywhere', (tester) async {
      await tester.pumpWidget(
        page(
          Column(
            children: [
              Pill('OK', () {}),
              RoundButton(Icons.close, 'Close', () {}, size: 28),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [PillChip('attic', () {}), PillChip('garden', () {}, hasDot: true)]),
              ),
            ],
          ),
        ),
      );
      for (final e in find.byType(Press).evaluate()) {
        expect(e.size!.height, greaterThanOrEqualTo(44));
        expect(e.size!.width, greaterThanOrEqualTo(44));
      }
      expect(find.byType(Press), findsNWidgets(4));
    });

    testWidgets('the keyboard reaches it and presses it, past one that is off', (tester) async {
      final pressed = <String>[];
      await tester.pumpWidget(
        page(
          Column(children: [const Pill('Off', null), Pill('Send', () => pressed.add('Send')), RoundButton(Icons.close, 'Close', () => pressed.add('Close'))]),
        ),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(pressed, ['Send', 'Close']);
      final rings = tester.widgetList<DecoratedBox>(find.descendant(of: find.byType(RoundButton), matching: find.byType(DecoratedBox)));
      expect(rings.any((d) => (d.decoration as BoxDecoration).border != null), isTrue);
    });

    testWidgets('one that is busy or off does nothing', (tester) async {
      var n = 0;
      await tester.pumpWidget(page(Column(children: [Pill('Busy', () => n++, isBusy: true), const Pill('Off', null)])));
      await tester.tap(find.text('Busy'));
      await tester.tap(find.text('Off'));
      expect(n, 0);
      expect(find.byType(SpinArc), findsOneWidget);
    });

    testWidgets('a long press and the other button of the mouse open the menu', (tester) async {
      final at = <Offset>[];
      await tester.pumpWidget(page(Press(onTap: () => fail('not a tap'), onMenu: at.add, child: const SizedBox(width: 200, height: 60))));
      await tester.longPress(find.byType(Press));
      await tester.tap(find.byType(Press), buttons: kSecondaryButton);
      expect(at, [const Offset(400, 300), const Offset(400, 300)]);
    });

    testWidgets('a screen reader hears one button with its words, and can press it', (tester) async {
      final handle = tester.ensureSemantics();
      var n = 0;
      await tester.pumpWidget(page(RoundButton(Icons.close, 'Close', () => n++)));
      final node = tester.getSemantics(find.byType(Press));
      expect(node, isSemantics(label: 'Close', isButton: true, hasTapAction: true, isEnabled: true));
      node.owner!.performAction(node.id, SemanticsAction.tap);
      expect(n, 1);
      handle.dispose();
    });
  });

  testWidgets('with very large words on a small phone nothing runs over', (tester) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      page(
        words: 2,
        by: Brightness.dark,
        SingleChildScrollView(
          child: Column(
            children: [
              SectionHead('All of them, and some more 12', side: Pill('Show', () {}, kind: PillKind.plain)),
              Nothing(
                Icons.search,
                'Nothing for “river”',
                'Try a name, a computer or a subject',
                button: Pill('Try it once more', () {}, kind: PillKind.ink, icon: Icons.refresh),
              ),
              PaperCard(
                child: Pill('Allow it this one time', () {}, kind: PillKind.tint, color: solis.color, isWide: true),
              ),
              const SkeletonRows(),
            ],
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('rows on their way come late, and then nothing moves', (tester) async {
    await tester.pumpWidget(page(const SkeletonRows()));
    double seen() => tester.widget<Opacity>(find.descendant(of: find.byType(SkeletonRows), matching: find.byType(Opacity))).opacity;
    expect(seen(), 0);
    await tester.pump(const Duration(milliseconds: 310));
    expect(seen(), 1);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  group('the made-up store', () {
    test('has a chat in every state, and side jobs only when asked', () {
      final s = FakeStore();
      expect({for (final r in s.rows) r.state}, ChatState.values.toSet());
      final l = s.listing();
      expect(l.needs.map((r) => r.id), [Who.menu, Who.approval]);
      expect(l.recent.first.id, Who.unread, reason: 'pinned');
      bool hasJob(Listing l) => l.all.any((s) => s.chats.any((c) => c.id == Who.job));
      expect(hasJob(l), isFalse);
      expect(hasJob(s.listing(jobs: true)), isTrue);
      expect(s.listing(words: 'river attic').found!.single.id, Who.asleep);
      s.open = Who.job;
      expect(s.listing().recent.map((r) => r.id), contains(Who.job));
    });

    test('a message goes, or stays there and can be sent again', () async {
      final s = FakeStore(), c = s.conversation(Who.empty);
      expect(s.conversation(Who.empty), same(c));
      s.troubles['send'] = DoorTrouble.noConnection;
      c.draft = 'Hello';
      final going = c.send();
      expect((c.bubbles.single.delivery, c.draft), (Delivery.sending, ''));
      await going;
      expect(c.bubbles.single.delivery, Delivery.notSent);
      expect(c.problem, isNotNull);
      await c.sendAgain(c.bubbles.single.id);
      expect(c.bubbles.single.delivery, Delivery.sent);
      expect(s.calls, ['send ${Who.empty} Hello', 'sendAgain ${Who.empty} sent-0']);
    });

    test('an answer takes the question away, and is written down', () async {
      final s = FakeStore(), c = s.conversation(Who.menu);
      await c.answer(c.ask!, const Choose(2));
      expect(c.ask, isNull);
      expect(s.row(Who.menu)!.state, ChatState.awake);
      expect(s.calls, ['answer ${Who.menu} Choose(2)']);
    });

    test('one that works is not put to sleep without a second word', () async {
      final s = FakeStore();
      await expectLater(s.sleep(Who.working), throwsA(isA<DoorTrouble>().having((e) => e.message, 'message', 'it stirs: works')));
      await s.sleep(Who.working, anyway: true);
      expect(s.row(Who.working)!.state, ChatState.asleep);
      expect(s.row(Who.working)!.work, isNull);
    });
  });
}
