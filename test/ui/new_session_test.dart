import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oc_next/door/trouble.dart';
import 'package:oc_next/state/model.dart';
import 'package:oc_next/ui/new_session.dart';
import 'package:oc_next/ui/parts.dart';
import 'package:oc_next/words.dart';

import '../support/fake_store.dart';
import '../support/seats.dart';
import '../support/stage.dart';

const _pane = {'session': 'main', 'pane': 'w9:p1'};
const _path = '/srv/code/github.com/demo-co';

void main() {
  setUp(() => lang = Lang.en);
  late FakeStore s;
  Object? opened;
  late List<Object?> settles;

  setUp(() {
    s = FakeStore();
    opened = null;
    settles = [
      {
        'ready': {
          '_0': {'id': Who.empty},
        },
      },
    ];
    s.answers['/one/folders'] = (q, _) => [
      for (final (i, n) in ['solis', 'river', 'homekeeper', 'night-watch', 'petkeeper', 'pigment', 'lantern', 'harbour'].indexed)
        {'path': '$_path/$n-oracle', 'name': n, 'used': 100 - i},
      if (q['account'] == '') {'path': '$_path/recipes', 'name': 'Recipes', 'used': 0},
    ];
    s.answers['/one/open'] = s.answers['/one/branch'] = (_, body) {
      opened = body;
      return _pane;
    };
    s.answers['/one/settle'] = (_, _) => settles.removeAt(0);
    s.answers['/one/trust'] = s.answers['/one/discard'] = (_, _) => {'ok': true};
  });

  Finder pill(String words) => find.widgetWithText(Pill, words);

  testWidgets('a computer, an oracle found by a few letters, a first task: then its chat is open', (t) async {
    await stage(t, (c) => startSession(c, s, host: 'studio'));
    expect(t.widget<Pill>(pill('Open on studio')).onTap, isNull);
    await t.enterText(find.byType(TextField).first, 'rec');
    await t.pumpAndSettle();
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'Read the recipes');
    await press(t, pill('Open on studio'));
    expect(opened, {'account': '', 'session': 'main', 'folder': '$_path/recipes'});
    expect(s.calls, contains('send ${Who.empty} Read the recipes'));
    expect(s.open, Who.empty);
    expect(find.text('New session'), findsNothing);
  });

  testWidgets('another computer has other folders, and the same oracle stays chosen', (t) async {
    await stage(t, (c) => startSession(c, s, host: 'studio'));
    await press(t, find.text('river'));
    await press(t, find.textContaining('attic'));
    await press(t, find.text('main  ada  1'));
    expect(find.byTooltip('Change'), findsOneWidget);
    await press(t, pill('Open on attic'));
    expect(opened, {'account': 'ada@attic', 'session': 'main', 'folder': '$_path/river-oracle'});
  });

  testWidgets('the folder that has to be trusted is named, and nothing goes on without a yes', (t) async {
    settles.insert(0, {'trust': <String, Object?>{}});
    await stage(t, (c) => startSession(c, s, host: 'studio'));
    await press(t, find.text('night-watch'));
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await t.pumpAndSettle();
    expect(find.text('$_path/night-watch-oracle'), findsOneWidget);
    expect(s.calls, isNot(contains('ask /one/trust')));
    await press(t, pill('Yes, go on'));
    expect(s.calls, contains('ask /one/trust'));
    expect(s.open, Who.empty);
  });

  testWidgets('Esc while it asks is a no', (t) async {
    settles.insert(0, {'trust': <String, Object?>{}});
    await stage(t, (c) => startSession(c, s, host: 'studio'));
    await press(t, find.text('night-watch'));
    await press(t, pill('Open on studio'));
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(s.calls.where((c) => c == 'ask /one/discard'), hasLength(1));
    expect(s.open, isNull);
  });

  testWidgets('closed while it is made, nothing is thrown, and the person stays where they are', (t) async {
    final wait = Completer<Object?>();
    s.answers['/one/settle'] = (_, _) => wait.future;
    await stage(t, (c) => startSession(c, s, host: 'studio'));
    await press(t, find.text('solis'));
    await t.ensureVisible(pill('Open on studio'));
    await t.tap(pill('Open on studio'));
    await t.pump();
    expect(find.text('Opening it on studio'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    wait.complete(settles.single);
    await t.pumpAndSettle();
    expect(s.open, isNull);
  });

  testWidgets('closed while it is made, and it does not come: that is said, and the task is there again', (t) async {
    final wait = Completer<Object?>();
    s.answers['/one/open'] = (_, _) => wait.future;
    await stage(t, (c) => startSession(c, s, host: 'studio'));
    await press(t, find.text('solis'));
    await t.enterText(find.byType(TextField), 'Read the recipes');
    await t.ensureVisible(pill('Open on studio'));
    await t.tap(pill('Open on studio'));
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    wait.completeError(const DoorTrouble(TroubleKind.refused, status: 502, message: 'there is no such folder'));
    await t.pump();
    await t.pump();
    expect(find.text('That folder is not on that computer any more.'), findsOneWidget);
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    expect(find.text('Read the recipes'), findsOneWidget);
  });

  testWidgets('a tap beside the form costs no words, and words that went are gone', (t) async {
    await stage(t, (c) => startSession(c, s, host: 'studio'));
    await t.enterText(find.byType(TextField).last, 'Read the recipes');
    await t.tapAt(const Offset(5, 5));
    await t.pumpAndSettle();
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    expect(find.text('Read the recipes'), findsOneWidget);
    await press(t, find.text('solis'));
    await press(t, pill('Open on studio'));
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    expect(find.text('Read the recipes'), findsNothing);
  });

  testWidgets('it comes while the form slides away: the page under it stays', (t) async {
    final wait = Completer<Object?>();
    s.answers['/one/settle'] = (_, _) => wait.future;
    await stage(t, (c) {
      Navigator.push(
        c,
        MaterialPageRoute<void>(
          builder: (c) => Scaffold(
            body: TextButton(onPressed: () => startSession(c, s), child: const Text('start')),
          ),
        ),
      );
    });
    await t.tap(find.text('start'));
    await t.pumpAndSettle();
    await press(t, find.text('solis'));
    final go = find.byWidgetPredicate((w) => w is Pill && w.isWide);
    await t.ensureVisible(go);
    await t.tap(go);
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pump();
    await t.pump(const Duration(milliseconds: 20));
    wait.complete(settles.single);
    await t.pumpAndSettle();
    expect(find.text('start'), findsOneWidget);
    expect(s.open, isNull);
  });

  testWidgets('the news do not change where it goes; when that is gone one picks anew', (t) async {
    await stage(t, (c) => startSession(c, s));
    final was = t.widgetList<Pill>(find.byWidgetPredicate((w) => w is Pill && w.isWide)).single.words;
    expect(was, 'Open on attic');
    await press(t, find.text('solis'));
    // by now studio has the fewest
    for (final id in [Who.menu, Who.working, Who.job]) {
      s.changeRow(id, state: ChatState.asleep);
    }
    await t.pumpAndSettle();
    expect(pill('Open on attic'), findsOneWidget);
    for (final r in s.rows.where((r) => r.body.host == 'attic').toList()) {
      s.changeRow(r.id, isSilent: true);
    }
    await t.pumpAndSettle();
    expect(find.textContaining('Open on'), findsNothing);
    expect(find.textContaining('not open there any more'), findsOneWidget);
    await press(t, find.textContaining('studio'));
    expect(pill('Open on studio'), findsOneWidget);
  });

  testWidgets('until the other computer has told its folders nothing is opened there', (t) async {
    await stage(t, (c) => startSession(c, s, host: 'studio'));
    await press(t, find.text('river'));
    final wait = Completer<Object?>();
    s.answers['/one/folders'] = (_, _) => wait.future;
    await press(t, find.textContaining('attic'));
    expect(t.widget<Pill>(pill('Open on attic')).onTap, isNull);
    wait.completeError(DoorTrouble.noConnection);
    await t.pumpAndSettle();
    expect(pill('Try again'), findsOneWidget);
  });

  testWidgets('a side job: the chat it comes from falls asleep, and nothing is made elsewhere for that', (t) async {
    await stage(t, (c) => branchOff(c, s, s.row(Who.menu)!));
    s.change(() => s.rows = [for (final r in s.rows) r.id == Who.menu || r.id == Who.job ? seated(r, '') : r]);
    await t.pumpAndSettle();
    expect(t.widget<Pill>(pill('Make it')).onTap, isNull);
    await press(t, find.text('attic'));
    await press(t, pill('Make it'));
    expect(opened, {'id': Who.unread, 'text': ''});
  });

  testWidgets('a side job: the folder that is asked about is the one that was made', (t) async {
    settles.insert(0, {'trust': <String, Object?>{}});
    s.answers['/one/branch'] = (_, _) => {..._pane, 'made': 'fix-gate-solis-1jan-fri2027'};
    await stage(t, (c) => branchOff(c, s, s.row(Who.menu)!));
    await t.enterText(find.byType(TextField).last, 'fix gate');
    await press(t, pill('Make it'));
    expect(find.text('$_path/solis-oracle · wt/fix-gate-solis-1jan-fri2027'), findsOneWidget);
  });

  testWidgets('what is left over could not be looked at: that is said, and one can look again; it begins to work meanwhile', (t) async {
    s.answers['/one/unsaved'] = (_, _) => ['what?'];
    await stage(t, (c) => closeJob(c, s, s.row(Who.job)!));
    expect(find.textContaining('could not be looked at'), findsOneWidget);
    s.answers['/one/unsaved'] = (_, _) => {
      'files': 2,
      'commits': 0,
      'beside': 0,
      'ignored': {'count': 0},
    };
    await press(t, pill('Look again'));
    expect(find.text('2 files are not committed'), findsOneWidget);
    s.changeRow(Who.job, state: ChatState.working);
    await t.pumpAndSettle();
    expect(find.text('It is at work'), findsOneWidget);
  });

  testWidgets('the answer to a close is lost, and the list says that it is closed', (t) async {
    s.answers['/one/unsaved'] = (_, _) => {'files': 0, 'commits': 0, 'beside': 0};
    s.answers['/one/close'] = (_, _) {
      Future.microtask(
        () => s.change(
          () => s.rows = [
            for (final r in s.rows)
              if (r.id != Who.job) r,
          ],
        ),
      );
      throw DoorTrouble.noConnection;
    };
    await stage(t, (c) => closeJob(c, s, s.row(Who.job)!));
    await press(t, pill('Close it now'));
    expect(find.text('Close this worktree'), findsNothing);
    expect(s.calls.where((c) => c == 'ask /one/close'), hasLength(1));
  });

  testWidgets('an older Mac says so, and it can be tried again', (t) async {
    final was = s.answers.remove('/one/folders')!;
    await stage(t, (c) => startSession(c, s, host: 'studio'));
    expect(find.textContaining('too old for this'), findsOneWidget);
    s.answers['/one/folders'] = was;
    await press(t, pill('Try again'));
    expect(find.text('solis'), findsOneWidget);
  });

  testWidgets('a side job: its name, and where', (t) async {
    await stage(t, (c) => branchOff(c, s, s.row(Who.menu)!));
    await t.enterText(find.byType(TextField).first, 'Fix the gate, please');
    await t.pumpAndSettle();
    expect(find.text('wt/fix-the-gate-…'), findsOneWidget);
    await press(t, find.text('attic'));
    await press(t, pill('Make it'));
    expect(opened, {'id': Who.unread, 'text': 'fix-the-gate'});
    expect(s.calls, contains('send ${Who.empty} Fix the gate, please'));
  });

  testWidgets('before a side job is closed it is said what is only there; then one is in the chat it came from', (t) async {
    final wait = Completer<Object?>();
    s.answers['/one/unsaved'] = (q, _) {
      expect(q, {'id': Who.job});
      return wait.future;
    };
    Object? closed;
    var n = 0;
    s.answers['/one/close'] = (_, body) {
      if (n++ == 0) throw const DoorTrouble(TroubleKind.refused, status: 502, message: 'it is not in that pane any more');
      return closed = body;
    };
    s.open = Who.job;
    await stage(t, (c) => closeJob(c, s, s.row(Who.job)!));
    expect(t.widget<Pill>(pill('Close it now')).onTap, isNull);
    wait.complete({
      'files': 2,
      'commits': 0,
      'beside': 0,
      'ignored': {'count': 0},
    });
    await t.pumpAndSettle();
    expect(find.text('2 files are not committed'), findsOneWidget);
    await press(t, pill('Close it now'));
    expect(find.textContaining('Another session runs in that pane'), findsOneWidget);
    await press(t, pill('Close it now'));
    expect(closed, {'id': Who.job});
    expect(s.open, Who.menu);
    expect(find.text('Close this worktree'), findsNothing);
  });

  testWidgets('an oracle\'s own chat is not closed', (t) async {
    await stage(t, (c) => closeJob(c, s, s.row(Who.menu)!));
    expect(find.text('Close this worktree'), findsNothing);
  });

  for (final (th, look) in [(true, Brightness.dark), (false, Brightness.light)]) {
    testWidgets('320 wide with words twice as large, ${look.name}', (t) async {
      lang = th ? Lang.th : Lang.en;
      settles = [
        {'trust': <String, Object?>{}},
      ];
      s.answers['/one/unsaved'] = (_, _) => {
        'files': 2,
        'commits': 3,
        'beside': 1,
        'ignored': {
          'count': 1,
          'files': 1,
          'bytes': 212,
          'things': [
            {'path': 'records/2026/a-long-name-of-a-file.sqlite', 'bytes': 212},
          ],
        },
      };
      await stage(t, (c) => startSession(c, s), width: 320, height: 568, words: 2, look: look);
      await press(t, find.text('river'));
      await press(t, find.byWidgetPredicate((w) => w is Pill && w.isWide));
      expect(find.textContaining(_path), findsOneWidget);
      await stage(t, (c) => branchOff(c, s, s.row(Who.menu)!), width: 320, height: 568, words: 2, look: look);
      await stage(t, (c) => closeJob(c, s, s.row(Who.job)!), width: 320, height: 568, words: 2, look: look);
      expect(t.takeException(), isNull);
    });
  }
}
