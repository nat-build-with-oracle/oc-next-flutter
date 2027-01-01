// ignore_for_file: avoid_print
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oc_next/door/door_client.dart';
import 'package:oc_next/state/door_store.dart';
import 'package:oc_next/state/keep.dart';
import 'package:oc_next/state/model.dart';
import 'package:oc_next/ui/canvas_page.dart';
import 'package:oc_next/ui/details_panel.dart';
import 'package:oc_next/ui/list_page.dart';
import 'package:oc_next/ui/mission_view.dart';
import 'package:oc_next/ui/theme.dart';
import 'package:oc_next/ui/tree_view.dart';
import 'package:oc_next/words.dart';

/// The tree and the details out of what a made-up Mac really tells: `DOOR=http://127.0.0.1:48110 flutter test test/live/shell_check.dart`
void main() {
  final door = Platform.environment['DOOR'];
  testWidgets('a made-up Mac', (t) async {
    lang = Lang.en;
    HttpOverrides.global = null;
    t.view
      ..physicalSize = const Size(330, 3000)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final look = ListLook()..asTree = true;
    Future<void> show(Widget w) => t.pumpWidget(
      MaterialApp(
        theme: appTheme(Brightness.light),
        home: Scaffold(body: w),
      ),
    );
    // the sockets need real time, and the screen is drawn in between
    Future<void> until(String what, bool Function() isSo) async {
      for (var i = 0; i < 100 && !isSo(); i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
        await t.pump();
      }
      expect(isSo(), isTrue, reason: what);
    }

    final store = (await t.runAsync(() async => DoorStore(door: DoorClient(DoorClient.address(door!), 'stage'), keep: MemoryKeep())))!;
    await until('listed', () => store.isListed && store.link.state == LinkState.online);
    await show(ListPage(store: store, look: look, onSettings: () {}, onPairAgain: null, onPage: (_) {}));
    await t.pump();
    final all = store.listing(jobs: true).all, here = hereOf(all);
    expect(here, isNotNull);
    for (final s in TreeNode.order(all)) {
      final n = TreeNode(s, look, here: here);
      print('${n.isOpen ? 'v' : '>'} ${s.look.name}');
      for (final p in n.spots) {
        print('    ${p.name} ${p.session}${p.main == null ? ' (side jobs only)' : ''}');
        for (final r in p.jobs) {
          print('      ${p.title(r)}');
        }
      }
      expect({for (final p in n.spots) ...p.rows.map((r) => r.id)}, {for (final c in s.chats) c.id});
    }
    expect(find.byType(TreeHead), findsNWidgets(all.length));
    expect(all.expand((s) => s.chats).any((c) => c.body.worktree != null), isTrue);
    print('missions ${hasMissions(store)}, canvases ${hasCanvases(store)}');

    final chat = all.expand((s) => s.chats).firstWhere((c) => c.body.agent == 'claude' && c.state == ChatState.awake);
    await show(DetailsPanel(store: store, id: chat.id));
    await until('a model', () => find.text('Model').evaluate().isNotEmpty);
    print([for (final w in t.widgetList<Text>(find.byType(Text))) w.data].join(' | '));
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.runAsync(() async => store.dispose());
  }, skip: door == null);
}
