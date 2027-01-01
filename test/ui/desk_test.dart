import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oc_next/desk/desk_page.dart';
import 'package:oc_next/desk/groups.dart';
import 'package:oc_next/door/trouble.dart';
import 'package:oc_next/state/model.dart';
import 'package:oc_next/ui/home.dart';
import 'package:oc_next/ui/theme.dart';
import 'package:oc_next/words.dart';

import '../support/fake_store.dart';

void main() {
  setUp(() => lang = Lang.en);

  Future<void> show(WidgetTester t, FakeStore s, double width, {double words = 1, double height = 1400, VoidCallback? onPairAgain}) async {
    t.view
      ..physicalSize = Size(width, height)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: appTheme(Brightness.light),
        builder: (c, child) => MediaQuery(
          data: MediaQuery.of(c).copyWith(disableAnimations: true, textScaler: TextScaler.linear(words)),
          child: child!,
        ),
        home: DeskPage(
          one: Home(
            store: s,
            onDisconnect: () {},
            onPairAgain: onPairAgain,
            chat: (_, id, ways) => Column(
              children: [
                Text('chat $id'),
                BackButton(onPressed: ways.onBack),
              ],
            ),
          ),
        ),
      ),
    );
    await t.pump(const Duration(milliseconds: 400));
  }

  test('everybody is there once, and who waits stands first', () {
    final s = FakeStore(), rows = deskRows(s.listing(jobs: true));
    expect(rows.map((r) => r.id).toSet(), s.rows.map((r) => r.id).toSet());
    expect(rows, hasLength(s.rows.length));
    final order = [for (final r in rows) doingOf(r).index];
    expect(order, [...order]..sort());
  });

  test('each way to group them leaves nobody out', () {
    final s = FakeStore(), rows = deskRows(s.listing(jobs: true));
    for (final by in DeskBy.values) {
      final groups = deskGroups(rows, s.hosts, by);
      expect(groups.expand((g) => g.rows).map((r) => r.id).toSet(), rows.map((r) => r.id).toSet(), reason: by.name);
      expect(groups.map((g) => g.id).toSet(), hasLength(groups.length));
    }
    final last = deskGroups(rows, s.hosts, DeskBy.computers).last;
    expect((last.title, last.isLost, last.about), ('garden', true, 'no answer'));
  });

  test('a computer without a session is still a computer', () {
    final groups = deskGroups(const [], const [HostInfo(host: 'barn')], DeskBy.computers);
    expect((groups.single.title, groups.single.rows.length), ('barn', 0));
  });

  testWidgets('one number, what they do, and who does not answer', (t) async {
    final s = FakeStore();
    await show(t, s, 1200);
    final rows = deskRows(s.listing(jobs: true)), awake = rows.where((r) => doingOf(r) != Doing.asleep).length;
    expect(find.text('$awake'), findsOneWidget);
    expect(find.text('on 3 computers'), findsOneWidget);
    expect(find.text('${rows.where((r) => doingOf(r) == Doing.waits).length} waiting for you'), findsOneWidget);
    expect(find.text('1 computer does not answer'), findsOneWidget);
  });

  testWidgets('a press unfolds a computer, and one on a session opens its chat beside the page', (t) async {
    final s = FakeStore();
    await show(t, s, 1300);
    await t.tap(find.text('attic').last);
    await t.pumpAndSettle(const Duration(milliseconds: 50), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 2)).catchError((_) => 0);
    final box = find.text('Solis').last;
    await t.ensureVisible(box);
    await t.tap(box);
    await t.pump(const Duration(milliseconds: 300));
    expect(s.open, isNotNull);
    expect(find.text('chat ${s.open}'), findsOneWidget);
    expect(find.text('on 3 computers'), findsOneWidget, reason: 'the page stays');
  });

  testWidgets('on a phone the chat takes the page, and back leads to it', (t) async {
    final s = FakeStore();
    await show(t, s, 390);
    s.change(() => s.open = Who.working);
    await t.pump();
    expect(find.text('chat ${Who.working}'), findsOneWidget);
    expect(find.text('on 3 computers'), findsNothing);
    await t.tap(find.byType(BackButton));
    await t.pump();
    expect(s.open, isNull);
    expect(find.text('on 3 computers'), findsOneWidget);
  });

  testWidgets('the other button of a mouse brings what one can do with somebody', (t) async {
    final s = FakeStore();
    await show(t, s, 1300);
    await t.tap(find.text('attic').last);
    await t.pump(const Duration(milliseconds: 300));
    final box = find.text('Solis').last;
    await t.ensureVisible(box);
    await t.tap(box, buttons: kSecondaryButton, kind: PointerDeviceKind.mouse);
    await t.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('sleep'), findsWidgets);
    expect(s.open, isNull);
  });

  testWidgets('no line: it says so and shows how it was; a key that is not taken can be made anew', (t) async {
    final s = FakeStore();
    var again = 0;
    await show(t, s, 1200, onPairAgain: () => again++);
    s.change(() => s.link = const Link(LinkState.offline, DoorTrouble.noConnection));
    await t.pump();
    expect(find.textContaining('This is how it was'), findsOneWidget);
    expect(find.text('on 3 computers'), findsOneWidget);
    s.change(() => s.link = const Link(LinkState.offline, DoorTrouble(TroubleKind.unpaired, status: 401)));
    await t.pump();
    await t.tap(find.textContaining('Pair again'));
    expect(again, 1);
  });

  testWidgets('nothing is too narrow for it, also with large words and in Thai', (t) async {
    for (final l in Lang.values) {
      lang = l;
      for (final (width, words) in [(320.0, 1.0), (390.0, 2.0), (700.0, 1.3), (1000.0, 2.0), (1600.0, 1.0)]) {
        final s = FakeStore();
        await t.pumpWidget(const SizedBox());
        await show(t, s, width, words: words, height: 3000);
        for (final by in [Icons.group_outlined, Icons.work_outline, Icons.computer_outlined]) {
          await t.tap(find.byIcon(by));
          await t.pump();
        }
        await t.tap(find.text('attic').last);
        await t.pump(const Duration(milliseconds: 300));
        expect(t.takeException(), isNull, reason: '$l $width $words');
      }
    }
  });
}
