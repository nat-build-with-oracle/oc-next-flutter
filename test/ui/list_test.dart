import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oc_next/door/trouble.dart';
import 'package:oc_next/door/wire.dart' show Body;
import 'package:oc_next/state/model.dart';
import 'package:oc_next/ui/canvas_page.dart';
import 'package:oc_next/ui/chat_row.dart';
import 'package:oc_next/ui/list_page.dart';
import 'package:oc_next/ui/mission_view.dart';
import 'package:oc_next/ui/parts.dart';
import 'package:oc_next/ui/rooms_page.dart';
import 'package:oc_next/ui/theme.dart';
import 'package:oc_next/words.dart';

import '../support/fake_store.dart';

final Map<String, Object> _told = {
  'canvases': <String, Object?>{},
  'missions': {
    solis.id: {
      'title': 'A new door',
      'milestones': [
        {'title': 'Paint it', 'state': 'doing'},
      ],
    },
  },
};

void main() {
  setUp(() => lang = Lang.en);

  final opened = <Widget>[];
  setUp(opened.clear);

  Future<void> show(
    WidgetTester t,
    FakeStore s, {
    bool isBeside = false,
    Size size = const Size(390, 1400),
    VoidCallback? onPairAgain,
    double words = 1,
  }) async {
    t.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: appTheme(Brightness.light),
        builder: (c, child) => MediaQuery(
          data: MediaQuery.of(c).copyWith(disableAnimations: true, textScaler: TextScaler.linear(words)),
          child: child!,
        ),
        home: Scaffold(
          body: ListPage(store: s, isBeside: isBeside, onSettings: () {}, onPairAgain: onPairAgain ?? () {}, onPage: opened.add),
        ),
      ),
    );
    await t.pump();
  }

  List<String> chats(WidgetTester t) => [for (final l in t.widgetList<ChatLine>(find.byType(ChatLine))) l.row.id];
  Finder chat(String id) => find.byWidgetPredicate((w) => w is ChatLine && w.row.id == id);
  Finder soul(String name) => find.byWidgetPredicate((w) => w is SoulLine && w.soul.look.name == name);

  testWidgets('what waits stands first, then the chats of lately with the pinned one on top, then everybody', (t) async {
    await show(t, FakeStore());
    expect(chats(t), [Who.menu, Who.approval, Who.unread, Who.working, Who.failed, Who.silent, Who.asleep]);
    expect(find.text('Waiting for you'), findsOneWidget);
    expect(find.text('All 4'), findsOneWidget);
    expect(t.getTopLeft(find.text('Waiting for you')).dy, lessThan(t.getTopLeft(find.text('Recent')).dy));
    expect(t.getTopLeft(find.text('Recent')).dy, lessThan(t.getTopLeft(find.text('All 4')).dy));
    expect(find.text('You: good night'), findsOneWidget);
    expect(find.text('garden: no answer'), findsOneWidget);
    expect(t.getTopLeft(find.byType(PillChip).first).dx, 16);
    expect(t.getSize(chat(Who.menu)).height, 68);
    expect(t.getSize(soul('Solis')).height, 50);
  });

  testWidgets('a tap opens what the line says', (t) async {
    final s = FakeStore();
    await show(t, s);
    await t.tap(chat(Who.failed));
    expect(s.open, Who.failed);
  });

  testWidgets('one that is in several places opens them below, and folds them again', (t) async {
    final s = FakeStore();
    await show(t, s);
    await t.tap(soul('River'));
    await t.pump();
    expect(s.open, isNull);
    final places = find.byType(PlaceLine);
    expect([for (final p in t.widgetList<PlaceLine>(places)) p.row.id], [Who.working, Who.asleep]);
    expect(t.getSize(places.first).height, 44);
    await t.tap(places.last);
    expect(s.open, Who.asleep);
    await t.tap(soul('River'));
    await t.pump();
    expect(places, findsNothing);
  });

  testWidgets('only those at work, and everybody again when nobody works', (t) async {
    final s = FakeStore();
    await show(t, s);
    await t.tap(find.text('1 at work'));
    await t.pump();
    expect([for (final w in t.widgetList<SoulLine>(find.byType(SoulLine))) w.soul.look.name], ['River']);
    s.changeRow(Who.working, state: ChatState.awake);
    await t.pump();
    expect(find.text('All 4'), findsOneWidget);
    expect(find.byType(SoulLine), findsNWidgets(4));
    expect(find.textContaining('at work'), findsNothing);
  });

  testWidgets('one computer alone, until it is gone', (t) async {
    final s = FakeStore();
    await show(t, s);
    await t.tap(find.widgetWithText(PillChip, 'garden'));
    await t.pump();
    expect(chats(t), [Who.silent]);
    expect(t.widget<PillChip>(find.widgetWithText(PillChip, 'garden')).isPale, isTrue);
    s.change(() => s.hosts = s.hosts.where((h) => h.host != 'garden').toList());
    await t.pump();
    expect(chats(t).length, greaterThan(3));
  });

  testWidgets('side jobs come and go with their button', (t) async {
    await show(t, FakeStore());
    await t.tap(soul('Solis'));
    await t.pump();
    expect(find.byType(PlaceLine), findsNWidgets(2));
    await t.tap(find.byIcon(Icons.more_horiz));
    await t.pumpAndSettle();
    await t.tap(find.text('Show side jobs (worktrees)'));
    await t.pumpAndSettle();
    expect(find.byType(PlaceLine), findsNWidgets(3));
    await show(t, FakeStore(), isBeside: true);
    await t.tap(find.byIcon(Icons.call_split));
    await t.pump();
    expect(find.byType(PlaceLine), findsNWidgets(2));
  });

  testWidgets('the head: a new session, and the pages this Mac knows; behind one button where it is narrow', (t) async {
    final s = FakeStore();
    for (final (isBeside, size) in [(true, const Size(400, 900)), (true, const Size(280, 900)), (false, const Size(320, 900))]) {
      opened.clear();
      await t.pumpWidget(const SizedBox());
      await show(t, s, isBeside: isBeside, size: size);
      expect(t.takeException(), isNull, reason: '$size');
      expect(find.byTooltip('New session').hitTestable(), findsOneWidget);
      final isBehind = !isBeside;
      expect(find.byTooltip('Rooms'), isBehind ? findsNothing : findsOneWidget, reason: '$size');
      if (isBehind) {
        await t.tap(find.byTooltip('More'));
        await t.pumpAndSettle();
      }
      // (it has told of no missions and no canvases: an older one never will)
      expect(find.text('Missions'), findsNothing);
      expect(find.text('Your canvas'), findsNothing);
      await t.tap(isBehind ? find.text('Rooms') : find.byTooltip('Rooms'));
      await t.pumpAndSettle();
      expect(opened.single, isA<RoomsPage>());
    }
  });

  testWidgets('missions and the canvas are there as soon as the Mac tells of them, and in a narrow list behind one button', (t) async {
    final s = FakeStore();
    await show(t, s, isBeside: true, size: const Size(400, 900));
    s.change(() => s.pages.addAll(_told));
    await t.pump();
    await t.tap(find.byTooltip('Missions'));
    await t.tap(find.byTooltip('Your canvas'));
    expect((opened.first.runtimeType, (opened.last as CanvasPage).of), (MissionsPage, ''));
    await show(t, s, isBeside: true, size: const Size(280, 900));
    expect(t.takeException(), isNull);
    expect(find.byTooltip('Missions'), findsNothing);
    await t.tap(find.byTooltip('More'));
    await t.pumpAndSettle();
    await t.tap(find.text('Missions'));
    await t.pumpAndSettle();
    expect(opened, hasLength(3));
  });

  testWidgets('a search finds by several words, and says when it finds nobody', (t) async {
    final s = FakeStore();
    await show(t, s);
    await t.enterText(find.byType(TextField), 'river attic');
    await t.pump();
    expect(chats(t), [Who.asleep]);
    expect(find.text('Recent'), findsNothing);
    await t.testTextInput.receiveAction(TextInputAction.search);
    expect(s.open, Who.asleep);
    await t.enterText(find.byType(TextField), 'zebra');
    await t.pump();
    expect(find.text('Nothing for “zebra”'), findsOneWidget);
    await t.tap(find.byIcon(Icons.close));
    await t.pump();
    expect(find.text('Recent'), findsOneWidget);
  });

  testWidgets('without a line it says what helps, and tries when asked', (t) async {
    final s = FakeStore();
    var pairs = 0;
    await show(t, s, onPairAgain: () => pairs++);
    expect(find.text('Try now'), findsNothing);
    s.change(() => s.link = const Link(LinkState.offline, DoorTrouble(TroubleKind.shut)));
    await t.pump();
    expect(find.textContaining('not open on studio'), findsOneWidget);
    s
      ..wait = Completer()
      ..troubles['refresh'] = DoorTrouble.noConnection;
    await t.tap(find.text('Try now'));
    await t.pump();
    await t.tap(find.text('Trying…'));
    expect(s.calls, ['refresh']);
    s.wait!.complete();
    await t.pump();
    await t.pump();
    expect(find.text('Try now'), findsOneWidget);
    s.change(() => s.link = const Link(LinkState.offline, DoorTrouble(TroubleKind.unpaired)));
    await t.pump();
    await t.tap(find.text('Pair again'));
    expect(pairs, 1);
  });

  testWidgets('the hint of the search is not cut beside the two buttons', (t) async {
    for (final l in Lang.values) {
      lang = l;
      for (final width in [280.0, 340.0]) {
        await show(t, FakeStore.empty(), isBeside: true, size: Size(width, 900));
        await t.pump(const Duration(seconds: 1));
        final hint = t.widget<TextField>(find.byType(TextField)).decoration!.hintText!;
        expect(t.renderObject<RenderParagraph>(find.text(hint)).didExceedMaxLines, isFalse, reason: '$l $width');
      }
    }
  });

  testWidgets('the wheel and the mouse reach the computers that run off the edge', (t) async {
    final s = FakeStore()..hosts = [for (var i = 0; i < 9; i++) HostInfo(host: 'computer-$i', kind: 'mini', chats: 1)];
    await show(t, s, isBeside: true, size: const Size(340, 900));
    double last() => t.getTopLeft(find.text('computer-8')).dx;
    final start = last(), mouse = TestPointer(1, PointerDeviceKind.mouse)..hover(t.getCenter(find.text('computer-0')));
    await t.sendEventToBinding(mouse.scroll(const Offset(0, 200)));
    await t.pump();
    expect(last(), start - 200);
    await t.drag(find.text('computer-1'), const Offset(-100, 0), kind: PointerDeviceKind.mouse);
    await t.pumpAndSettle();
    expect(last(), lessThan(start - 250));
    await t.sendEventToBinding(mouse.scroll(const Offset(0, 9000)));
    await t.pumpAndSettle();
    await t.tap(find.text('computer-8'));
    await t.pump();
    expect(t.widget<PillChip>(find.widgetWithText(PillChip, 'computer-8')).isOn, isTrue);
  }, variant: TargetPlatformVariant.desktop());

  testWidgets('before the Mac has told anything: rows on their way, but not without a line', (t) async {
    final s = FakeStore.empty();
    await show(t, s);
    double seen() => t.widget<Opacity>(find.descendant(of: find.byType(SkeletonRows), matching: find.byType(Opacity))).opacity;
    expect(seen(), 0);
    await t.pump(const Duration(milliseconds: 350));
    expect(seen(), 1);
    s.change(() => s.link = const Link(LinkState.offline));
    await t.pump();
    expect(find.byType(SkeletonRows), findsNothing);
    s.change(() {
      s.link = const Link(LinkState.online);
      s.isListed = true;
    });
    await t.pump();
    expect(find.text('No oracles yet'), findsOneWidget);
  });

  testWidgets('a pull asks again', (t) async {
    final s = FakeStore();
    await show(t, s, size: const Size(390, 700));
    await t.fling(find.byType(ListView), const Offset(0, 400), 1000);
    await t.pumpAndSettle();
    expect(s.calls, ['refresh']);
  });

  group('the menu', () {
    Future<void> menu(WidgetTester t, String id, String item) async {
      await t.longPress(chat(id));
      await t.pumpAndSettle();
      await t.tap(find.text(item));
      await t.pumpAndSettle();
    }

    testWidgets('pins, from the other button of the mouse too', (t) async {
      final s = FakeStore();
      await show(t, s);
      await t.tap(chat(Who.failed), buttons: kSecondaryButton, kind: PointerDeviceKind.mouse);
      await t.pumpAndSettle();
      expect(s.open, isNull);
      await t.tap(find.text('Pin to the top'));
      await t.pumpAndSettle();
      expect(s.calls, ['pin ${Who.failed} true']);
      await menu(t, Who.failed, 'Unpin');
      expect(s.calls.last, 'pin ${Who.failed} false');
    });

    testWidgets('wakes one that sleeps, and offers neither where the computer does not answer', (t) async {
      final s = FakeStore();
      await show(t, s);
      await menu(t, Who.asleep, 'Wake');
      expect(s.calls, ['wake ${Who.asleep}']);
      await t.longPress(chat(Who.silent));
      await t.pumpAndSettle();
      expect(find.text('Pin to the top'), findsOneWidget);
      expect(find.text('Let it sleep'), findsNothing);
    });

    testWidgets('one that sleeps after an answer that failed is woken, and not sent to sleep again', (t) async {
      final s = FakeStore()..changeRow(Who.asleep, state: ChatState.failed);
      await show(t, s);
      final deeds = [for (final d in deedsOf(s, s.row(Who.asleep)!).first) d.words];
      expect(deeds, ['Pin to the top', 'Wake']);
    });

    testWidgets('the page that stands there is not begun anew by its own button', (t) async {
      final s = FakeStore()..pages.addAll(_told);
      await t.pumpWidget(
        MaterialApp(
          theme: appTheme(Brightness.light),
          home: Scaffold(
            body: ListPage(
              store: s,
              isBeside: true,
              page: RoomsPage(store: s),
              onSettings: () {},
              onPairAgain: null,
              onPage: opened.add,
            ),
          ),
        ),
      );
      await t.tap(find.byTooltip('Rooms'));
      expect(opened, isEmpty);
      await t.tap(find.byTooltip('Missions'));
      expect(opened.single, isA<MissionsPage>());
    });

    testWidgets('a quiet one sleeps at once, one at work only after a second yes', (t) async {
      final s = FakeStore();
      await show(t, s);
      await menu(t, Who.unread, 'Let it sleep');
      expect(s.calls, ['sleep ${Who.unread}']);
      s.calls.clear();
      await menu(t, Who.working, 'Let it sleep');
      expect(find.text('It is at work.'), findsOneWidget);
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(s.calls, ['sleep ${Who.working}']);
      await menu(t, Who.working, 'Let it sleep');
      await t.tap(find.text('Let it sleep'));
      await t.pumpAndSettle();
      expect(s.calls.last, 'sleep ${Who.working} anyway');
      expect(s.row(Who.working)!.state, ChatState.asleep);
    });

    testWidgets('what went wrong is said', (t) async {
      final s = FakeStore()..troubles['wake'] = const DoorTrouble(TroubleKind.refused, status: 409, message: 'it did not wake');
      await show(t, s);
      await t.longPress(chat(Who.asleep));
      await t.pumpAndSettle();
      await t.tap(find.text('Wake'));
      await t.pump(const Duration(seconds: 1));
      await t.pump(const Duration(seconds: 1));
      expect(find.textContaining('it did not wake'), findsOneWidget);
    });
  });

  testWidgets('a piece of news builds only the row it is about', (t) async {
    final s = FakeStore();
    await show(t, s);
    final before = {for (final w in t.widgetList<ChatLine>(find.byType(ChatLine))) w.row.id: w};
    s.changeRow(Who.failed, line: 'Something new');
    await t.pump();
    expect(find.text('Something new'), findsOneWidget);
    for (final w in t.widgetList<ChatLine>(find.byType(ChatLine))) {
      expect(identical(w, before[w.row.id]), w.row.id != Who.failed, reason: w.row.id);
    }
  });

  testWidgets('only what is on the screen is built', (t) async {
    final s = FakeStore();
    final soul = s.row(Who.failed)!.soul;
    Body body(int i) =>
        Body(id: 'many-$i', session: '', target: '', user: 'kim', host: 'attic', hsession: '', pane: '', title: '', agent: 'claude', status: '', cwd: '/');
    s.rows = [for (var i = 0; i < 300; i++) ChatRow(body: body(i), soul: soul, name: 'Solis', place: 'attic $i', state: ChatState.needsYou)];
    await show(t, s, size: const Size(390, 700));
    expect(find.byType(ChatLine, skipOffstage: false).evaluate().length, lessThan(25));
  });

  testWidgets('another language reaches the rows, and nothing breaks with Thai, large words and a narrow list', (t) async {
    final s = FakeStore();
    lang = Lang.th;
    await show(t, s, isBeside: true, size: const Size(280, 3000), words: 2);
    expect(t.takeException(), isNull);
    expect(find.text('คุณ: good night'), findsOneWidget);
    lang = Lang.en;
    await show(t, s, isBeside: true, size: const Size(280, 3000));
    expect(find.text('You: good night'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  test('the time of a row', () {
    final now = DateTime(2026, 12, 31, 1, 30);
    String at(DateTime d) => rowTime(d.millisecondsSinceEpoch.toDouble(), now: now);
    expect(at(DateTime(2026, 12, 31, 0, 5)), '00:05');
    expect(at(DateTime(2026, 12, 30, 23, 50)), '23:50');
    expect(at(DateTime(2026, 12, 30, 9)), 'Yesterday');
    expect(at(DateTime(2026, 12, 28, 9)), 'Mon');
    expect(at(DateTime(2026, 12, 21, 9)), '21 Dec');
    lang = Lang.th;
    expect(at(DateTime(2026, 12, 21, 9)), '21 ธ.ค.');
    expect(rowTime(0), '');
  });
}
