import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oc_next/door/trouble.dart';
import 'package:oc_next/state/model.dart';
import 'package:oc_next/ui/chat_page.dart';
import 'package:oc_next/ui/parts.dart';
import 'package:oc_next/ui/rooms_page.dart';
import 'package:oc_next/words.dart';

import '../support/fake_store.dart';
import '../support/seats.dart';
import '../support/stage.dart';

void main() {
  setUp(() => lang = Lang.en);
  late FakeStore s;

  setUp(() {
    s = FakeStore();
    alone(s);
    for (final (i, id) in [Who.menu, Who.working, Who.empty, Who.job].indexed) {
      sit(s, id, 'w7:p${i + 1}', room: 'Lamp');
    }
  });
  Future<void> page(WidgetTester t, {double width = 1000, double height = 800, double words = 1, Brightness look = Brightness.light}) => stage(
    t,
    (c) => Navigator.push(c, MaterialPageRoute<void>(builder: (_) => RoomsPage(store: s))),
    width: width,
    height: height,
    words: words,
    look: look,
  );
  Finder pill(String words) => find.widgetWithText(Pill, words);
  List<String> seen(WidgetTester t) => [for (final c in t.widgetList<ChatPage>(find.byType(ChatPage))) c.id];
  List<String> opens() => [
    for (final c in s.calls)
      if (c.startsWith('open ')) c.substring(5),
  ];

  testWidgets('a room: its name, who sits there, and who waits', (t) async {
    await page(t);
    expect(find.text('Lamp'), findsOneWidget);
    expect(find.text('4 · studio · 1 waits for you'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Room Lamp, Solis waiting for you, River working, .*1 waits for you')), findsOneWidget);
  });

  testWidgets('wide: as many chats as there is room for, each read in its turn; afterwards what was open is open again', (t) async {
    s.open = Who.failed;
    s.calls.clear();
    await page(t);
    await press(t, find.text('Lamp'));
    await t.pump(const Duration(seconds: 7));
    expect(seen(t), [Who.menu, Who.working, Who.empty]);
    expect(opens(), [Who.menu, Who.working, Who.empty]);
    // the one that does not fit comes when it is asked for, and the one that was there longest goes
    await press(t, find.widgetWithText(PillChip, 'Solis · fix-login'));
    await t.pump(const Duration(seconds: 3));
    expect(seen(t), [Who.working, Who.empty, Who.job]);
    await t.tap(find.bySemanticsLabel('Leave the room'));
    await t.pumpAndSettle();
    expect(s.open, Who.failed);
  });

  testWidgets('something new in one of them: it is read, once, and nothing is while nothing is new', (t) async {
    await page(t, width: 1400);
    await press(t, find.text('Lamp'));
    await t.pump(const Duration(seconds: 9));
    expect(seen(t), hasLength(4));
    s.calls.clear();
    s.change(() {});
    await t.pump(const Duration(seconds: 3));
    expect(opens(), isEmpty);
    s.changeRow(Who.working, state: ChatState.awake, line: 'All green');
    await t.pump(const Duration(seconds: 3));
    expect(opens(), [Who.working]);
    // who is written to is the open one
    await t.tap(find.descendant(of: find.byWidgetPredicate((w) => w is ChatPage && w.id == Who.empty), matching: find.byType(TextField)));
    await t.pump();
    expect(s.open, Who.empty);
  });

  testWidgets('two with a draft do not open each other for ever', (t) async {
    // as the real list: whoever is not open shows the draft
    String line(String id) => s.open == id ? 'All green' : 'Draft: and then';
    var isOn = false;
    s.addListener(() {
      if (isOn) return;
      isOn = true;
      for (final id in [Who.menu, Who.empty]) {
        if (s.row(id)!.line != line(id)) s.changeRow(id, line: line(id));
      }
      isOn = false;
    });
    await page(t, width: 1400);
    await press(t, find.text('Lamp'));
    // (frame by frame, or nobody would see the draft come and go)
    Future<void> wait() async {
      for (var i = 0; i < 60; i++) {
        await t.pump(const Duration(milliseconds: 200));
      }
    }

    await wait();
    s.calls.clear();
    await wait();
    expect(opens(), isEmpty);
  });

  testWidgets('the one that is written to is open again when another one was read', (t) async {
    await page(t, width: 1400);
    await press(t, find.text('Lamp'));
    await t.pump(const Duration(seconds: 9));
    await t.tap(find.descendant(of: find.byWidgetPredicate((w) => w is ChatPage && w.id == Who.empty), matching: find.byType(TextField)));
    await t.pump();
    s.changeRow(Who.working, state: ChatState.awake);
    await t.pump();
    expect(s.open, Who.working);
    await t.pump(const Duration(seconds: 3));
    expect(s.open, Who.empty);
  });

  testWidgets('left at once: what was open is open again, and stays', (t) async {
    s.open = Who.failed;
    await page(t, width: 1400);
    await press(t, find.text('Lamp'));
    expect(s.open, isNot(Who.failed));
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pump();
    s.changeRow(Who.working, state: ChatState.awake);
    await t.pump(const Duration(milliseconds: 20));
    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
    expect(find.byType(ChatPage), findsNothing);
    expect(s.open, Who.failed);
  });

  testWidgets('a chat that is none of the room is opened from in there: the room makes way for it', (t) async {
    s.open = Who.failed;
    await page(t, width: 1400);
    await press(t, find.text('Lamp'));
    await t.pump(const Duration(seconds: 9));
    s.open = Who.unread;
    await t.pumpAndSettle();
    expect(find.byType(ChatPage), findsNothing);
    expect(s.open, Who.unread);
  });

  testWidgets('who has gone to another room has no seat here, and is not parted from that', (t) async {
    await page(t, width: 1400);
    await press(t, find.text('Lamp'));
    await t.pump(const Duration(seconds: 9));
    s.change(() => s.rows = [for (final r in s.rows) r.id == Who.job || r.id == Who.empty ? seated(r, r.id == Who.job ? 'w8:p1' : 'w8:p2', room: 'Gate') : r]);
    await t.pump(const Duration(seconds: 3));
    expect(seen(t), [Who.menu, Who.working]);
    alone(s);
    await t.pump(const Duration(seconds: 3));
    // (they sit apart: there is nothing to part)
    expect(pill('Part it'), findsNothing);
    await t.pump(const Duration(seconds: 9));
  });

  testWidgets('the room is made while nobody looks any more: why not is said at the foot', (t) async {
    alone(s);
    final wait = Completer<Object?>();
    s.answers['/one/gather'] = (_, _) => wait.future;
    await page(t);
    await press(t, pill('New room'));
    await press(t, find.text('River'));
    await press(t, find.text('Homekeeper'));
    await t.ensureVisible(pill('Make it, with 2'));
    await t.tap(pill('Make it, with 2'));
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    wait.completeError(const DoorTrouble(TroubleKind.refused, status: 502, message: 'nobody was moved'));
    await t.pump();
    await t.pump();
    expect(find.text('Nobody was moved. Try again.'), findsOneWidget);
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('a phone: one after the other, with tabs', (t) async {
    await page(t, width: 390);
    await press(t, find.text('Lamp'));
    expect(seen(t), [Who.menu]);
    await press(t, find.widgetWithText(PillChip, 'River'));
    await t.pump(const Duration(seconds: 3));
    expect(seen(t), [Who.working]);
    expect(s.open, Who.working);
  });

  testWidgets('who sleeps keeps the seat, and is woken with the room', (t) async {
    await page(t, width: 1400);
    sit(s, Who.empty, '');
    s.answers['/one/room'] = (_, body) => {
      'up': <String, Object?>{},
      'wrong': {Who.empty: 'its herdr session does not run'},
    };
    await press(t, find.text('Lamp'));
    await t.pump(const Duration(seconds: 9));
    expect(seen(t), contains(Who.empty));
    await press(t, pill('Wake 1 more'));
    expect(find.textContaining('Homekeeper: The herdr of its team does not run'), findsOneWidget);
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('parted after a yes, and not before', (t) async {
    s.answers['/one/part'] = (_, _) {
      alone(s);
      return {'ok': true};
    };
    await page(t);
    await press(t, pill('Part it'));
    expect(s.calls, isEmpty);
    await press(t, find.descendant(of: find.byType(AlertDialog), matching: pill('Part it')));
    expect(s.calls, ['ask /one/part']);
    expect(find.text('No room yet'), findsOneWidget);
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('a room is made of those one picks, and opens', (t) async {
    alone(s);
    Object? said;
    s.answers['/one/gather'] = (_, body) {
      if (said == null) {
        said = '';
        throw const DoorTrouble(TroubleKind.refused, status: 502, message: 'nobody was moved');
      }
      said = body;
      sit(s, Who.working, 'w9:p1', room: 'Gate');
      sit(s, Who.empty, 'w9:p2', room: 'Gate');
      return {'ok': true};
    };
    await page(t);
    await press(t, pill('New room'));
    expect(t.widget<Pill>(pill('Make it')).onTap, isNull);
    await press(t, find.text('River'));
    // somebody of another session of herdr cannot come
    expect(find.textContaining('another session, they cannot sit together'), findsWidgets);
    await press(t, find.text('Night Watch'));
    await press(t, find.text('Homekeeper'));
    await t.enterText(find.byType(TextField), 'Gate');
    await press(t, pill('Make it, with 2'));
    expect(find.text('Nobody was moved. Try again.'), findsOneWidget);
    await press(t, pill('Make it, with 2'));
    expect(said, {
      'ids': [Who.working, Who.empty],
      'name': 'Gate',
    });
    await t.pump(const Duration(seconds: 5));
    expect(seen(t), [Who.working, Who.empty]);
  });

  testWidgets('an older Mac', (t) async {
    alone(s);
    await page(t);
    await press(t, pill('New room'));
    await press(t, find.text('River'));
    await press(t, find.text('Homekeeper'));
    await press(t, pill('Make it, with 2'));
    expect(find.textContaining('too old for this'), findsOneWidget);
  });

  for (final (th, look) in [(true, Brightness.dark), (false, Brightness.light)]) {
    testWidgets('320 wide with words twice as large, ${look.name}', (t) async {
      lang = th ? Lang.th : Lang.en;
      await page(t, width: 320, height: 568, words: 2, look: look);
      sit(s, Who.empty, '');
      await t.pumpAndSettle();
      await t.tap(find.bySemanticsLabel(th ? 'สร้างห้อง' : 'New room'));
      await t.pumpAndSettle();
      await t.tap(find.byIcon(Icons.close));
      await t.pumpAndSettle();
      await press(t, find.text('Lamp'));
      await t.pump(const Duration(seconds: 3));
      expect(seen(t), hasLength(1));
      expect(t.takeException(), isNull);
      alone(s);
      await t.pump(const Duration(seconds: 3));
      expect(t.takeException(), isNull);
    });
  }
}
