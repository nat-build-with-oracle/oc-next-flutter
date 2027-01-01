import 'dart:async';
import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oc_next/door/trouble.dart';
import 'package:oc_next/state/canvas.dart';
import 'package:oc_next/state/model.dart';
import 'package:oc_next/ui/canvas_board.dart';
import 'package:oc_next/ui/canvas_near.dart';
import 'package:oc_next/ui/canvas_page.dart';
import 'package:oc_next/ui/canvas_parts.dart';
import 'package:oc_next/ui/canvas_pictures.dart';
import 'package:oc_next/ui/theme.dart';
import 'package:oc_next/words.dart';

import '../support/fake_store.dart';

Map<String, Object?> _shot(String id, {double w = 400, double h = 600, String? title, Object? was, String? link, String? say}) => {
  'id': id, 'sum': 's-$id', 'w': w, 'h': h, 'title': ?title, 'was': ?was, 'link': ?link, 'say': ?say, //
};

void main() {
  const soul = 'demo-co/solis-oracle';
  final desktop = TargetPlatformVariant.only(TargetPlatform.macOS);
  late FakeStore s;
  late List<Map<Object?, Object?>> told;
  late double now;
  late List<Object?> rows;

  Map<String, Object?> row(String id, double ago, List<Object?> things, {String? title, String? ask, Object? mine, bool isMine = false}) => {
    'id': id,
    'of': 'solis-oracle',
    'at': now - ago,
    'changed': now - ago,
    'title': ?title,
    'ask': ?ask,
    'things': things,
    'mine': ?mine,
    if (isMine) 'isMine': true, //
  };

  setUp(() {
    lang = Lang.en;
    s = FakeStore();
    told = [];
    now = DateTime.now().millisecondsSinceEpoch.toDouble();
    rows = [
      row(
        'k3f7',
        240000,
        [
          _shot('k3f7a', title: 'The sun'),
          _shot(
            'k3f7b',
            title: 'Leaves',
            was: [
              {'sum': 'old', 'w': 400, 'h': 400},
            ],
          ),
        ],
        title: 'Poster',
        ask: 'Which one?',
        mine: {'seen': now},
      ),
      row(
        'w5n2',
        7200000,
        [
          {'id': 'w5n2a', 'words': 'No photo on the poster: it comes out grey in print.'},
        ],
        title: 'To remember',
        mine: {'seen': now},
      ),
      row(
        'h5v8',
        9000000,
        [
          {
            'id': 'h5v8a',
            'list': [
              {'words': 'Read 3 stations', 'done': true},
              {'words': 'Wipe the lens'},
            ],
          },
        ],
        title: 'Each morning',
        mine: {'seen': now},
      ),
      row(
        'c8t4',
        90000000,
        [_shot('c8t4a', w: 1600, h: 900, link: 'https://pages.garden.example/colours', say: 'Six of them')],
        title: 'Colours',
        mine: {
          'seen': now,
          'said': {
            'c8t4a': {
              'words': 'less red',
              'sum': 's-c8t4a',
              'at': [
                [0.5, 0.5],
              ],
            },
          },
        },
      ),
    ];
    s.pages['canvases'] = {
      'solis-oracle': {'at': now, 'asks': true, 'mark': 'm1'},
    };
    s.answers['/one/canvas'] = (_, _) => {'mark': 'm1', 'rows': rows};
    s.answers['/one/canvas/picture'] = (_, _) => pngWide;
    s.answers['/one/done'] = (_, body) {
      told.addAll(((body as Map)['deeds'] as List).cast());
      return {'ok': true};
    };
  });

  Widget page(String of, {double words = 1, Brightness light = Brightness.light, bool reader = false}) => MaterialApp(
    theme: appTheme(light),
    builder: (c, child) => MediaQuery(
      data: MediaQuery.of(c).copyWith(disableAnimations: true, textScaler: TextScaler.linear(words), accessibleNavigation: reader),
      child: child!,
    ),
    home: CanvasPage(store: s, of: of),
  );

  Future<void> show(
    WidgetTester t, {
    double width = 390,
    double height = 844,
    double words = 1,
    Brightness light = Brightness.light,
    String of = soul,
    bool reader = false,
  }) async {
    t.view
      ..physicalSize = Size(width, height)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(page(of, words: words, light: light, reader: reader));
    await t.pumpAndSettle();
  }

  CanvasBoardState board(WidgetTester t) => t.state(find.byType(CanvasBoard));
  Finder tile(String thing) => find.byWidgetPredicate((w) => w is PictureTile && w.thing.id == thing);

  testWidgets('everything that can lie there is shown', (t) async {
    await show(t, width: 1100, height: 1400);
    expect(find.text('Solis’s canvas'), findsOneWidget);
    expect(find.text('2 drafts wait for you'), findsOneWidget);
    for (final words in [
      'Which one?',
      'The sun',
      'Leaves',
      'To remember',
      'No photo on the poster: it comes out grey in print.',
      'Read 3 stations',
      'Wipe the lens',
      'pages.garden.example',
      'You: less red',
      'Solis: Six of them',
    ]) {
      expect(find.text(words), findsOneWidget, reason: words);
    }
    // (how many versions there are, and where the person pointed)
    expect(find.descendant(of: tile('k3f7b'), matching: find.text('2')), findsOneWidget);
    expect(find.descendant(of: tile('c8t4a'), matching: find.byType(CanvasMark)), findsOneWidget);
  });

  testWidgets('a draft is taken, and another one instead', (t) async {
    await show(t);
    await t.tap(find.text('Take B'));
    await t.pumpAndSettle();
    expect(told.single, containsPair('takes', 'k3f7b'));
    expect(find.text('You took B'), findsOneWidget);
    expect(find.text('Take A'), findsNothing);
    await t.tap(tile('k3f7a'));
    await t.pumpAndSettle();
    await t.tap(find.text('Take A instead'));
    await t.pumpAndSettle();
    expect(told.last, containsPair('takes', 'k3f7a'));
    expect(find.text('You took A'), findsOneWidget);
  });

  testWidgets('none of them, and why', (t) async {
    await show(t);
    await t.tap(find.text('None of them…'));
    await t.pumpAndSettle();
    expect(told, isEmpty);
    await t.enterText(find.byType(TextField), 'too loud');
    await t.tap(find.text('Tell it'));
    await t.pumpAndSettle();
    expect(told.single, containsPair('none', 'too loud'));
    expect(find.text('You took none of them: too loud'), findsOneWidget);
  });

  testWidgets('near: a place, a word, a version; and what was not sent is there again', (t) async {
    await show(t);
    await t.tap(tile('k3f7b'));
    await t.pumpAndSettle();
    final picture = find.descendant(of: find.byType(CanvasNear), matching: find.byType(CanvasPicture));
    await t.tapAt(t.getTopLeft(picture) + Offset(t.getSize(picture).width * 0.25, t.getSize(picture).height * 0.75));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('ring')), findsOneWidget);
    await t.enterText(find.byType(TextField), 'this leaf');
    await t.tap(find.bySemanticsLabel('Close (esc)'));
    await t.pumpAndSettle();
    expect(told, isEmpty);
    await t.tap(tile('k3f7b'));
    await t.pumpAndSettle();
    expect(find.text('this leaf'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Send'));
    await t.pumpAndSettle();
    expect(told.single, containsPair('says', 'this leaf'));
    final at = (told.single['at'] as List).cast<double>();
    expect(at[0], closeTo(0.25, 0.02));
    expect(at[1], closeTo(0.75, 0.02));
    expect(find.byType(CanvasNear), findsNothing);
    // an older version: the word is about that one, and nobody can take it
    await t.tap(tile('k3f7b'));
    await t.pumpAndSettle();
    expect(find.text('Take B'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Version 1 of 2'));
    await t.pumpAndSettle();
    expect(find.text('Take B'), findsNothing);
    await t.enterText(find.byType(TextField), 'rather this');
    await t.testTextInput.receiveAction(TextInputAction.send);
    await t.pumpAndSettle();
    expect(told.last, containsPair('about', 'old'));
    expect(told, hasLength(2));
  });

  testWidgets('near: keys and a swipe go on by one, Esc leads back', (t) async {
    await show(t, width: 1000);
    await t.tap(tile('k3f7a'));
    await t.pumpAndSettle();
    String thing() => t.widget<CanvasPicture>(find.descendant(of: find.byType(CanvasNear), matching: find.byType(CanvasPicture))).version.sum;
    expect(thing(), 's-k3f7a');
    await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await t.pumpAndSettle();
    expect(thing(), 's-k3f7b');
    await t.drag(find.descendant(of: find.byType(CanvasNear), matching: find.byType(CanvasPicture)), const Offset(200, 0));
    await t.pumpAndSettle();
    expect(thing(), 's-k3f7a');
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(find.byType(CanvasNear), findsNothing);
  }, variant: desktop);

  testWidgets('taken down, and put back', (t) async {
    await show(t);
    await t.longPress(tile('k3f7a'));
    await t.pumpAndSettle();
    await t.tap(find.text('Take it down'));
    await t.pumpAndSettle();
    expect(find.text('Which one?'), findsNothing);
    expect(told.single, allOf(containsPair('isDown', true), containsPair('none', '')));
    await t.tap(find.text('Put it back'));
    await t.pumpAndSettle();
    expect(told.last, containsPair('isDown', false));
    expect(tile('k3f7a'), findsOneWidget);
  });

  testWidgets('without a line: it is said, and goes when the line is back', (t) async {
    await show(t);
    s.change(() => s.link = const Link(LinkState.offline, DoorTrouble.noConnection));
    await t.tap(find.text('Take A'));
    await t.pumpAndSettle();
    expect(told, isEmpty);
    expect(find.textContaining('1 thing you did is not on the Mac yet'), findsOneWidget);
    s.change(() => s.link = const Link(LinkState.online));
    await t.pumpAndSettle();
    expect(told, hasLength(1));
    expect(find.textContaining('not on the Mac yet'), findsNothing);
  });

  testWidgets('what its oracle has not heard: nobody is there, or nobody knows', (t) async {
    rows = [
      row(
        'a111',
        10,
        [_shot('a111a')],
        title: 'One',
        mine: {
          'seen': now,
          'owed': [
            {'words': 'x', 'stuck': true},
          ],
        },
      ),
    ];
    await show(t);
    expect(find.text('Nobody knows whether Solis heard it'), findsOneWidget);
    await t.tap(find.text('It heard'));
    await t.pumpAndSettle();
    expect(told.single, containsPair('again', false));
    expect(find.textContaining('Nobody knows'), findsNothing);
  });

  testWidgets('it is seen after a second in the window, and not before', (t) async {
    rows = [
      row('n111', 10, [_shot('n111a')], title: 'New'),
      for (var i = 0; i < 12; i++) row('far$i', 1000.0 + i, [_shot('far${i}a', w: 900, h: 900)], title: 'Far $i'),
    ];
    await show(t);
    expect(find.bySemanticsLabel('New'), findsWidgets);
    expect(told, isEmpty);
    await t.pump(const Duration(milliseconds: 1100));
    await t.pumpAndSettle();
    final seen = [for (final d in told) '${d['row']}'];
    expect(seen, contains('solis-oracle/n111'));
    expect(seen, isNot(contains('solis-oracle/far11')));
  });

  group('the board', () {
    setUp(() {
      rows = [
        for (var i = 0; i < 60; i++) row('r${'$i'.padLeft(2, '0')}', i * 1000.0, [_shot('r${i}a', w: 1000, h: 800)], title: 'Row $i', mine: {'seen': now}),
      ];
    });

    testWidgets('only what is in sight is built, and only its pictures are fetched', (t) async {
      await show(t, width: 800, height: 700);
      expect(tile('r0a'), findsOneWidget);
      expect(tile('r59a'), findsNothing);
      expect(s.calls.where((c) => c.endsWith('picture')).length, lessThan(20));
      await t.sendKeyEvent(LogicalKeyboardKey.end);
      await t.pumpAndSettle();
      expect(tile('r59a'), findsOneWidget);
      expect(tile('r0a'), findsNothing);
      // all of it lies in the window, and under the last line there is room for the buttons
      expect(t.getRect(tile('r59a')).bottom, lessThan(700));
    }, variant: desktop);

    testWidgets('a finger pushes it, and never out of the window', (t) async {
      await show(t);
      final top = t.getTopLeft(tile('r0a'));
      await t.dragFrom(const Offset(200, 600), const Offset(30, -150));
      await t.pumpAndSettle();
      expect(t.getTopLeft(tile('r0a')).dy, lessThan(top.dy - 100));
      expect(t.getTopLeft(tile('r0a')).dx, top.dx);
      await t.dragFrom(const Offset(200, 300), const Offset(0, 500));
      await t.pumpAndSettle();
      expect(t.getTopLeft(tile('r0a')), top);
    });

    testWidgets('two fingers bring it near, what lies between them stays, and it snaps to the width', (t) async {
      await show(t);
      final a = await t.startGesture(const Offset(150, 400)), b = await t.startGesture(const Offset(250, 400));
      for (var i = 0; i < 10; i++) {
        await a.moveBy(const Offset(-10, 0));
        await b.moveBy(const Offset(10, 0));
      }
      await a.up();
      await b.up();
      await t.pumpAndSettle();
      expect(board(t).view.zoom, greaterThan(1.8));
      final percent = (board(t).view.zoom * 100).round();
      await t.tap(find.bySemanticsLabel('$percent percent. Back to the width'));
      await t.pumpAndSettle();
      expect(board(t).view.zoom, 1);
    });

    testWidgets('the wheel scrolls, with Ctrl it zooms around the pointer, and the trackpad does both', (t) async {
      await show(t, width: 800, height: 700);
      final mouse = TestPointer(1, PointerDeviceKind.mouse)..hover(const Offset(300, 300));
      final v = board(t).view;
      await t.sendEventToBinding(mouse.scroll(const Offset(0, 200)));
      await t.pumpAndSettle();
      expect(v.zoom, 1);
      expect(v.pan.dy, -200);
      final box = t.getTopLeft(find.byType(CanvasBoard)), under = (const Offset(300, 300) - box - v.pan) / v.zoom;
      await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await t.sendEventToBinding(mouse.scroll(const Offset(0, -200)));
      await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await t.pumpAndSettle();
      expect(v.zoom, closeTo(1.65, 0.01));
      final still = (const Offset(300, 300) - box - v.pan) / v.zoom;
      expect((still - under).distance, lessThan(0.01));
      final pad = await t.createGesture(kind: PointerDeviceKind.trackpad);
      final was = v.pan;
      await pad.panZoomStart(const Offset(300, 300));
      for (var i = 1; i < 5; i++) {
        await pad.panZoomUpdate(const Offset(300, 300), pan: Offset(0, -40.0 * i));
      }
      await pad.panZoomEnd();
      await t.pumpAndSettle();
      expect(v.pan.dy, lessThan(was.dy - 60));
    }, variant: desktop);

    testWidgets('all of it at once, and back', (t) async {
      await show(t, width: 800, height: 700);
      await t.tap(find.bySemanticsLabel('See all of it (1)'));
      await t.pumpAndSettle();
      await t.pumpAndSettle();
      expect(tile('r0a'), findsOneWidget);
      expect(tile('r59a'), findsOneWidget);
      expect(t.getRect(tile('r59a')).bottom, lessThanOrEqualTo(700));
      await t.sendKeyEvent(LogicalKeyboardKey.digit0);
      await t.pumpAndSettle();
      expect(board(t).view.zoom, 1);
    }, variant: desktop);

    testWidgets('Tab brings what it reaches into the window', (t) async {
      await show(t, width: 800, height: 500);
      for (var i = 0; i < 24; i++) {
        await t.sendKeyEvent(LogicalKeyboardKey.tab);
        await t.pumpAndSettle();
        final on = FocusManager.instance.primaryFocus!.context!.findRenderObject()! as RenderBox;
        final r = on.localToGlobal(Offset.zero) & on.size;
        if (find.byType(CanvasBoard).evaluate().isNotEmpty && r.height < 400) expect(r.overlaps(const Rect.fromLTWH(0, 0, 800, 500)), isTrue, reason: '$i $r');
      }
    }, variant: desktop);
  });

  testWidgets('a plain list, the newest first, where a screen reader begins', (t) async {
    final handle = t.ensureSemantics();
    rows = [rows[3], ...rows.take(3)];
    await show(t, reader: true, height: 3000);
    expect(find.byType(CanvasBoard), findsNothing);
    final tops = [
      for (final w in ['Poster', 'To remember', 'Each morning', 'Colours']) t.getTopLeft(find.text(w).first).dy,
    ];
    expect(tops, [...tops]..sort());
    expect(find.bySemanticsLabel('Look at A · The sun'), findsOneWidget);
    await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(t, meetsGuideline(iOSTapTargetGuideline));
    await t.tap(find.text('Take A'));
    await t.pumpAndSettle();
    expect(told.single, containsPair('takes', 'k3f7a'));
    await t.tap(find.bySemanticsLabel('Show the canvas'));
    await t.pumpAndSettle();
    expect(find.byType(CanvasBoard), findsOneWidget);
    handle.dispose();
  });

  testWidgets('narrow, and with very large words, by day and at night', (t) async {
    for (final light in Brightness.values) {
      for (final isList in [false, true]) {
        Canvases.at(s).isList = isList;
        await show(t, width: 320, height: 568, words: 2, light: light);
        expect(t.takeException(), isNull);
        // (no word is broken in two)
        expect(t.getSize(find.bySemanticsLabel('Take A').first).height, lessThan(70));
        await t.tap(isList ? find.byType(PictureTile).first : tile('k3f7a'));
        await t.pumpAndSettle();
        expect(find.byType(CanvasNear), findsOneWidget);
        expect(t.takeException(), isNull);
        Navigator.of(t.element(find.byType(CanvasNear))).pop();
        await t.pumpAndSettle();
      }
    }
  });

  testWidgets('an older Mac, an empty canvas, and one that cannot be read', (t) async {
    s.pages.clear();
    await show(t);
    expect(hasCanvases(s), isFalse);
    expect(find.text('Oracle One on the Mac has to be updated.'), findsOneWidget);
    s.pages['canvases'] = <String, Object?>{};
    s.change(() {});
    await t.pumpAndSettle();
    expect(find.text('Solis puts here what it wants you to see'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    s = FakeStore()
      ..pages['canvases'] = {
        'solis-oracle': {'at': 1, 'mark': 'x'},
      };
    s.answers['/one/canvas'] = (_, _) => throw DoorTrouble.noConnection;
    await show(t);
    expect(find.text('The canvas cannot be read'), findsOneWidget);
    s.answers['/one/canvas'] = (_, _) => {'mark': 'x', 'rows': rows};
    await t.tap(find.text('Try again'));
    await t.pumpAndSettle();
    expect(find.text('Which one?'), findsOneWidget);
  });

  testWidgets('one’s own canvas: a picture goes there once, and there is nobody to say something to', (t) async {
    final was = pickForCanvas;
    addTearDown(() => pickForCanvas = was);
    pickForCanvas = () async => ('gate.png', pngWide);
    s.pages['canvases'] = {
      '': {'at': 0, 'mark': 'a'},
    };
    s.answers['/one/canvas'] = (_, _) => {
      'mark': 'a',
      'rows': [
        {
          ...row('m2x9', 5, [_shot('m2x9a', title: 'The gate')], isMine: true),
          'of': '',
        },
      ],
    };
    s.answers['/one/file'] = (_, _) => utf8.encode('{"path":"p.png"}');
    final gate = Completer<Object?>();
    s.answers['/one/canvas/put'] = (_, _) => gate.future;
    await show(t, of: '');
    expect(find.text('Your canvas'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Put a picture on your canvas'));
    await t.pump();
    await t.pump();
    expect(find.bySemanticsLabel('The picture is on its way'), findsOneWidget);
    gate.completeError(DoorTrouble.noConnection);
    await t.pumpAndSettle();
    expect(find.textContaining('nobody knows whether the picture got there'), findsOneWidget);
    expect(s.calls.where((c) => c.endsWith('put')), hasLength(1));
    await t.tap(tile('m2x9a'));
    await t.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
  });

  // ── what would hurt somebody ──

  testWidgets('a word stays with the picture it was begun about, when its oracle puts another one there meanwhile', (t) async {
    await show(t);
    await t.tap(tile('k3f7a'));
    await t.pumpAndSettle();
    final picture = find.descendant(of: find.byType(CanvasNear), matching: find.byType(CanvasPicture));
    await t.tapAt(t.getCenter(picture));
    await t.enterText(find.byType(TextField), 'darker here');
    await t.pumpAndSettle();
    void swap(String sum, List<String> was, String mark) {
      rows[0] = row(
        'k3f7',
        240000,
        [
          {
            ..._shot('k3f7a', title: 'The sun'),
            'sum': sum,
            'was': [
              for (final w in was) {'sum': w, 'w': 400, 'h': 600},
            ],
          },
          _shot('k3f7b', title: 'Leaves'),
        ],
        title: 'Poster',
        ask: 'Which one?',
        mine: {'seen': now},
      );
      s.change(
        () => s.pages['canvases'] = {
          'solis-oracle': {'at': now, 'asks': true, 'mark': mark},
        },
      );
    }

    swap('other', ['s-k3f7a'], 'm2');
    await t.pumpAndSettle();
    expect(t.widget<CanvasPicture>(picture).version.sum, 's-k3f7a');
    // (also when one leaves and comes back)
    await t.tap(find.bySemanticsLabel('Close (esc)'));
    await t.pumpAndSettle();
    await t.tap(tile('k3f7a'));
    await t.pumpAndSettle();
    expect(t.widget<CanvasPicture>(picture).version.sum, 's-k3f7a');
    expect(find.byKey(const ValueKey('ring')), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Send'));
    await t.pumpAndSettle();
    expect(told.single, allOf(containsPair('about', 's-k3f7a'), containsPair('at', [0.5, 0.5])));
    // and where that picture is gone, the place on it is gone, too
    await t.tap(tile('k3f7a'));
    await t.pumpAndSettle();
    await t.tapAt(t.getCenter(picture));
    await t.enterText(find.byType(TextField), 'and here');
    swap('third', [], 'm3');
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('ring')), findsNothing);
    expect(find.text('and here'), findsOneWidget);
  });

  testWidgets('a picture goes onto the canvas where it was asked for, whatever stands there when it is picked', (t) async {
    final was = pickForCanvas, picked = Completer<(String, Uint8List)?>();
    addTearDown(() => pickForCanvas = was);
    pickForCanvas = () => picked.future;
    Object? body;
    s.answers['/one/file'] = (_, _) => utf8.encode('{"path":"p.png"}');
    s.answers['/one/canvas/put'] = (_, b) {
      body = b;
      return {'id': 'x'};
    };
    await show(t);
    await t.tap(find.bySemanticsLabel('Put a picture there for Solis, who hears of it in its chat'));
    await t.pump();
    // (the same place shows another canvas, as at the right of a wide window)
    await t.pumpWidget(page('demo-co/river-oracle'));
    picked.complete(('gate.png', pngWide));
    await t.pumpAndSettle();
    expect(body, containsPair('of', 'solis-oracle'));
  });

  testWidgets('the field on the board is not behind the keyboard', (t) async {
    rows = [
      row('k3f7', 240000, [_shot('k3f7a'), _shot('k3f7b')], title: 'Poster', ask: 'Which one?', mine: {'seen': now}),
      for (var i = 0; i < 4; i++) row('r$i', 300000.0 + i, [_shot('r${i}a')], mine: {'seen': now}),
    ];
    await show(t, height: 640);
    await t.tap(find.text('None of them…'));
    await t.pumpAndSettle();
    t.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(t.view.resetViewInsets);
    await t.pumpAndSettle();
    final field = t.getRect(find.byType(TextField));
    expect(field.bottom, lessThanOrEqualTo(340));
    expect(field.top, greaterThan(50));
    expect(t.getRect(find.text('Tell it')).bottom, lessThanOrEqualTo(340));
  });

  testWidgets('drafts that are too narrow side by side stand one under the other, and the whole question is read', (t) async {
    const ask = 'Which of these four would you hang over the door at home?';
    rows = [
      row(
        'k3f7',
        240000,
        [_shot('k3f7a', w: 300, h: 660, title: 'Lanterns'), for (final l in 'bcd'.split('')) _shot('k3f7$l', w: 1600, h: 900, title: 'Lanterns $l')],
        title: 'Poster',
        ask: ask,
        mine: {'seen': now},
      ),
    ];
    for (final words in [1.0, 2.0]) {
      await show(t, width: 320, height: 2400, words: words);
      expect(t.takeException(), isNull);
      for (final l in 'ABCD'.split('')) {
        expect(t.getSize(find.bySemanticsLabel('Take $l')).width, greaterThanOrEqualTo(44), reason: '$l $words');
      }
      bool isCut(Element e) => (e.renderObject! as RenderParagraph).didExceedMaxLines;
      expect(find.text(ask).evaluate().where((e) => !isCut(e)), isNotEmpty);
      // near, too, where it is answered
      await t.tap(tile('k3f7b'));
      await t.pumpAndSettle();
      expect(find.descendant(of: find.byType(CanvasNear), matching: find.text(ask)).evaluate().where((e) => !isCut(e)), isNotEmpty);
      expect(t.takeException(), isNull);
      await t.tap(find.bySemanticsLabel('Close (esc)'));
      await t.pumpAndSettle();
    }
  });

  testWidgets('near: a long page is read with the keys', (t) async {
    rows = [
      row('p1', 10, [_shot('p1a', w: 800, h: 6000)], title: 'A page', mine: {'seen': now}),
    ];
    await show(t, width: 1000, height: 700);
    await t.tap(tile('p1a'));
    await t.pumpAndSettle();
    final picture = find.descendant(of: find.byType(CanvasNear), matching: find.byType(CanvasPicture)), top = t.getTopLeft(picture).dy;
    await t.sendKeyEvent(LogicalKeyboardKey.pageDown);
    await t.pumpAndSettle();
    expect(t.getTopLeft(picture).dy, lessThan(top - 100));
    await t.sendKeyEvent(LogicalKeyboardKey.home);
    await t.pumpAndSettle();
    expect(t.getTopLeft(picture).dy, top);
  }, variant: desktop);

  testWidgets('odd answers of the door throw nothing into the screen', (t) async {
    rows = [
      {
        ...row('o1', 0, [
          {'id': 'o1a', 'sum': 'x'},
        ], title: 'No size'),
        'at': 1e300,
        'changed': 1e300,
        'mine': {'seen': 1e300},
      },
      row('o2', 5, [_shot('o2a', w: 1e308, h: 1e-10), _shot('o2b', w: -5, h: 0)], title: 'Odd size', mine: {'seen': now}),
      row(
        'o3',
        6,
        [
          {'id': ''},
        ],
        title: 'Nothing in it',
        mine: {'seen': now},
      ),
    ];
    for (final isList in [false, true]) {
      Canvases.at(s).isList = isList;
      await show(t, height: 2000);
      expect(t.takeException(), isNull);
      expect(find.text('No size'), findsOneWidget);
    }
    await t.tap(tile('o1a'));
    await t.pumpAndSettle();
    expect(t.getSize(find.descendant(of: find.byType(CanvasNear), matching: find.byType(CanvasPicture))).shortestSide, greaterThan(40));
  });
}
