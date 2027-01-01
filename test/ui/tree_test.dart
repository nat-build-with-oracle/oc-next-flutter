import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oc_next/app.dart';
import 'package:oc_next/door/wire.dart' show Body;
import 'package:oc_next/state/keep.dart';
import 'package:oc_next/state/model.dart';
import 'package:oc_next/state/pairing.dart';
import 'package:oc_next/ui/chat_row.dart';
import 'package:oc_next/ui/home.dart';
import 'package:oc_next/ui/list_page.dart';
import 'package:oc_next/ui/theme.dart';
import 'package:oc_next/ui/tree_view.dart';
import 'package:oc_next/words.dart';

import '../support/fake_store.dart';

final _now = DateTime.now();

ChatRow _row(
  String id, {
  String host = 'studio',
  String session = 'main',
  String? job,
  ChatState state = ChatState.awake,
  int? hours,
  bool isUnread = false,
  SoulLook soul = solis,
  String title = 'Solis',
}) => ChatRow(
  body: Body(
    id: id,
    session: id,
    target: host == 'studio' ? '' : 'kim@$host',
    user: 'kim',
    host: host,
    hsession: session,
    pane: state == ChatState.asleep ? '' : 'w1:$id',
    title: title,
    agent: 'claude',
    status: 'idle',
    cwd: '/srv/${soul.id}${job == null ? '' : '/wt/$job'}',
  ),
  soul: soul,
  name: soul.name,
  place: [host, ?job].join(' · '),
  state: state,
  isUnread: isUnread,
  talked: hours == null ? 0 : _now.subtract(Duration(hours: hours)).millisecondsSinceEpoch.toDouble(),
);

void main() {
  setUp(() => lang = Lang.en);

  TreeNode node(List<ChatRow> chats, {ListLook? look, String? open}) => TreeNode(
    SoulRow(look: solis, chats: chats),
    look ?? ListLook(),
    open: open,
    here: 'studio',
    now: _now,
  );
  List<String> told(TreeNode n) => [for (final r in n.rows) r.id];

  group('who stands where', () {
    test('this computer first, then by name; each place once, with its side jobs below', () {
      final spots = spotsOf(
        SoulRow(
          look: solis,
          chats: [
            _row('g', host: 'garden'),
            _row('a', host: 'attic'),
            _row('j', job: 'move db'),
            _row('m'),
            _row('o', session: 'other'),
          ],
        ),
        'studio',
      );
      expect(
        [for (final p in spots) '${p.name}/${p.session}:${p.rows.map((r) => r.id).join()}'],
        ['studio/main:mj', 'studio/other:o', 'attic/main:a', 'garden/main:g'],
      );
      expect(spots.first.title(spots.first.jobs.single), 'move db');
    });

    test('a side job is counted under its chat, and shows with all of them, when asked for, or while it is open', () {
      final chats = [_row('m', hours: 1), _row('j', job: 'move db')];
      expect(told(node(chats)), ['m']);
      expect(told(node(chats, open: 'j')), ['m', 'j']);
      expect(told(node(chats, look: ListLook()..jobs = true)), ['m', 'j']);
      final look = ListLook()..turn('jobs:${solis.id}:kim@studio/main');
      expect(told(node(chats, look: look)), ['m', 'j']);
      // without a chat over them nobody would know of them
      expect(told(node([_row('j', job: 'a'), _row('k', job: 'b')])), ['j', 'k']);
    });

    test('open where something goes on, until somebody says otherwise', () {
      final quiet = [_row('m', hours: 80), _row('a', host: 'attic')], lively = [_row('m', hours: 3), _row('a', host: 'attic')];
      expect(node(quiet).isOpen, isFalse);
      expect(node(lively).isOpen, isTrue);
      expect(node([_row('m'), _row('a', host: 'attic', state: ChatState.working)]).isOpen, isTrue);
      final look = ListLook()..turn(node(lively).key);
      expect(node(lively, look: look).isOpen, isFalse);
      // that was said of an oracle one talked with: once it is quiet it is folded by itself, and not opened by that
      expect(node(quiet, look: look).isOpen, isFalse);
    });

    test('the newest talk first, then by name', () {
      SoulRow soul(SoulLook l, int? hours) => SoulRow(
        look: l,
        chats: [_row(l.name, soul: l, hours: hours)],
      );
      final all = TreeNode.order([soul(homekeeper, null), soul(nightWatch, 9), soul(solis, 2), soul(river, null)]);
      expect([for (final s in all) s.look.name], ['Solis', 'Night Watch', 'Homekeeper', 'River']);
    });
  });

  Future<ListLook> show(WidgetTester t, FakeStore s, {ListLook? look, bool isBeside = false, double width = 390, double words = 1}) async {
    t.view
      ..physicalSize = Size(width, 2400)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final l = look ?? (ListLook()..asTree = true);
    await t.pumpWidget(
      MaterialApp(
        theme: appTheme(Brightness.light),
        builder: (c, child) => MediaQuery(
          data: MediaQuery.of(c).copyWith(disableAnimations: true, textScaler: TextScaler.linear(words)),
          child: child!,
        ),
        home: Scaffold(
          body: ListPage(store: s, look: l, isBeside: isBeside, onSettings: () {}, onPairAgain: null, onPage: (_) {}),
        ),
      ),
    );
    await t.pump();
    return l;
  }

  Finder head(String name) => find.byWidgetPredicate((w) => w is TreeHead && w.node.soul.look.name == name);
  List<String> leaves(WidgetTester t) => [for (final l in t.widgetList<TreeLeaf>(find.byType(TreeLeaf))) l.row.id];

  testWidgets('the switch makes the list a tree and back, and what waits stays on top', (t) async {
    final s = FakeStore(now: _now), look = await show(t, s, look: ListLook());
    expect(find.text('Recent'), findsOneWidget);
    await t.tap(find.byIcon(Icons.account_tree_outlined));
    await t.pump();
    expect(look.asTree, isTrue);
    expect(find.text('Recent'), findsNothing);
    expect(find.text('Waiting for you'), findsOneWidget);
    expect(find.byType(ChatLine), findsNWidgets(2));
    expect(find.byType(TreeHead), findsNWidgets(4));
    await t.tap(find.byIcon(Icons.account_tree_outlined));
    await t.pump();
    expect(find.text('Recent'), findsOneWidget);
  });

  testWidgets('a tap opens a computer, folds an oracle, and brings its side jobs out', (t) async {
    final s = FakeStore(now: _now);
    await show(t, s);
    expect(leaves(t), containsAllInOrder([Who.menu, Who.unread]));
    expect(leaves(t), isNot(contains(Who.job)));
    await t.tap(find.bySemanticsLabel('Show 1 side job'));
    await t.pump();
    expect(leaves(t), containsAllInOrder([Who.menu, Who.job, Who.unread]));
    await t.tap(find.bySemanticsLabel('Hide 1 side job'));
    await t.pump();
    expect(leaves(t), isNot(contains(Who.job)));
    await t.tap(head('Solis'));
    await t.pump();
    expect(leaves(t), isNot(contains(Who.menu)));
    expect(s.open, isNull);
    // (folded, it still says that somebody waits there)
    expect(find.descendant(of: head('Solis'), matching: find.byType(StateMark)), findsOneWidget);
    await t.tap(find.byWidgetPredicate((w) => w is TreeLeaf && w.row.id == Who.working));
    expect(s.open, Who.working);
  });

  testWidgets('one that is in one place has no branches, and a tap opens it', (t) async {
    final s = FakeStore()..rows = [_row('only', host: 'attic')];
    await show(t, s);
    expect(leaves(t), isEmpty);
    expect(find.text('attic  main'), findsOneWidget);
    await t.tap(head('Solis'));
    expect(s.open, 'only');
  });

  testWidgets('a piece of news builds only the line it is about', (t) async {
    final s = FakeStore(now: _now);
    await show(t, s);
    final before = {for (final w in t.widgetList<TreeLeaf>(find.byType(TreeLeaf))) w.row.id: w};
    s.changeRow(Who.unread, isUnread: false);
    await t.pump();
    for (final w in t.widgetList<TreeLeaf>(find.byType(TreeLeaf))) {
      expect(identical(w, before[w.row.id]), w.row.id != Who.unread, reason: w.row.id);
    }
  });

  testWidgets('with large words, in a narrow list, in both languages', (t) async {
    for (final l in Lang.values) {
      lang = l;
      for (final (width, words) in [(280.0, 1.0), (280.0, 2.0), (320.0, 2.0)]) {
        for (final isBeside in [true, false]) {
          await t.pumpWidget(const SizedBox());
          final s = FakeStore(now: _now)..open = Who.job;
          await show(t, s, isBeside: isBeside, width: width, words: words);
          expect(t.takeException(), isNull, reason: '$l $width $words $isBeside');
          expect(leaves(t), contains(Who.job));
          for (final w in find.byType(TreeLeaf).evaluate()) {
            expect(w.size!.height, greaterThanOrEqualTo(44));
          }
        }
      }
    }
  });

  testWidgets('what was set up is there after a restart; what was folded lies with its Mac and goes with it', (t) async {
    final vault = MemoryVault(Pairing(address: Uri.parse('https://studio.example.ts.net:4749'), key: 'old')), keep = MemoryKeep(), looks = MemoryKeep();
    await looks.write('look.json', jsonEncode({'theme': 'dark'}));
    Future<ListLook> start() async {
      await t.pumpWidget(const SizedBox());
      await t.pumpWidget(OneApp(vault: vault, keep: keep, looks: looks));
      for (var i = 0; i < 5; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      return t.widget<Home>(find.byType(Home)).look!;
    }

    addTearDown(() => t.pumpWidget(const SizedBox()));
    final first = await start();
    expect((first.asTree, first.jobs, first.details, first.side), (false, false, true, null));
    first
      ..change(() {
        first
          ..asTree = true
          ..jobs = true
          ..details = false
          ..side = 412;
      })
      ..turn('tree:demo-co/solis-oracle:true');
    final next = await start();
    expect((next.asTree, next.jobs, next.details, next.side), (true, true, false, 412));
    expect(next.turned, {'tree:demo-co/solis-oracle:true'});
    expect(t.widget<MaterialApp>(find.byType(MaterialApp)).themeMode, ThemeMode.dark);
    expect('${looks.all}', isNot(contains('solis')));
    t.widget<Home>(find.byType(Home)).onDisconnect();
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect([for (final k in keep.macs.values) ...k.all.keys], isEmpty);
  });
}
