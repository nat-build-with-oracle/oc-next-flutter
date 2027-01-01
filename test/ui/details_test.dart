import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oc_next/door/trouble.dart';
import 'package:oc_next/door/wire.dart' show Body;
import 'package:oc_next/state/model.dart';
import 'package:oc_next/ui/canvas_page.dart';
import 'package:oc_next/ui/chat_page.dart';
import 'package:oc_next/ui/chat_row.dart' show PlaceLine;
import 'package:oc_next/ui/details_panel.dart';
import 'package:oc_next/ui/home.dart';
import 'package:oc_next/ui/list_page.dart';
import 'package:oc_next/ui/mission_parts.dart' show goToChat;
import 'package:oc_next/ui/theme.dart';
import 'package:oc_next/ui/tree_view.dart';
import 'package:oc_next/words.dart';

import '../support/fake_store.dart';

/// The details in the window they belong to, and the pages that take the place of a chat.
void main() {
  setUp(() => lang = Lang.en);
  final phone = TargetPlatformVariant.only(TargetPlatform.iOS), desktop = TargetPlatformVariant.only(TargetPlatform.macOS);

  void size(WidgetTester t, double width, [double height = 1400]) => t.view
    ..physicalSize = Size(width, height)
    ..devicePixelRatio = 1;

  Future<void> show(WidgetTester t, FakeStore s, double width, {ListLook? look, double words = 1}) async {
    size(t, width);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: appTheme(Brightness.light),
        builder: (c, child) => MediaQuery(
          data: MediaQuery.of(c).copyWith(disableAnimations: true, textScaler: TextScaler.linear(words)),
          child: child!,
        ),
        home: Home(
          store: s,
          look: look,
          onDisconnect: () {},
          chat: (_, id, ways) =>
              ChatPage(key: ValueKey(id), store: s, id: id, onBack: ways.onBack, onDetails: ways.onDetails, hasDetails: ways.hasDetails, onPage: ways.onPage),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  final panel = find.byType(DetailsPanel), page = find.byKey(const ValueKey('a page'));
  Finder inPanel(Finder f) => find.descendant(of: panel, matching: f);

  /// What an entry of the list does, with a page that is only here.
  Future<void> goTo(WidgetTester t, [Widget to = const _Page()]) async {
    t.widget<ListPage>(find.byType(ListPage, skipOffstage: false)).onPage!(to);
    await t.pumpAndSettle();
  }

  testWidgets('from 1100 on it stands beside the chat, 330 wide, and the head of the chat closes and opens it', (t) async {
    final s = FakeStore()..open = Who.job, look = ListLook();
    await show(t, s, 1100, look: look);
    expect(t.getSize(panel).width, 330);
    expect(t.getSize(find.byType(ChatPage)).width, greaterThanOrEqualTo(320));
    await t.tap(find.descendant(of: find.byType(ChatPage), matching: find.byIcon(Icons.info_outline)));
    await t.pumpAndSettle();
    expect((panel.evaluate().length, look.details), (0, false));
    await t.tap(find.byIcon(Icons.info_outline));
    await t.pumpAndSettle();
    await t.tap(inPanel(find.byIcon(Icons.close)));
    await t.pumpAndSettle();
    expect(panel, findsNothing);
    look.change(() => look.details = true);
    size(t, 1099);
    await t.pumpAndSettle();
    expect(panel, findsNothing);
  }, variant: phone);

  testWidgets('a list that was made wide leaves the chat its 320', (t) async {
    await show(t, FakeStore()..open = Who.job, 1100, look: ListLook()..side = 520);
    expect(t.getSize(find.byType(ChatPage)).width, greaterThanOrEqualTo(319));
  }, variant: phone);

  testWidgets('a width that was dragged is told once, at the end, to be kept', (t) async {
    final look = ListLook();
    var told = 0;
    await show(t, FakeStore(), 1000, look: look);
    look.addListener(() => told++);
    await t.drag(find.byKey(const ValueKey('edge')), const Offset(60, 0), kind: PointerDeviceKind.mouse);
    await t.pumpAndSettle();
    expect(told, 1);
    expect(look.side, closeTo(400, 5));
    expect(look.toJson()['side'], look.side);
  }, variant: desktop);

  testWidgets('on a phone a tap on the name brings it as a sheet, and it goes to another chat of the same oracle', (t) async {
    final s = FakeStore()..open = Who.menu;
    await show(t, s, 390);
    expect(panel, findsNothing);
    await t.tap(find.descendant(of: find.byType(ChatPage), matching: find.text('Solis')));
    await t.pumpAndSettle();
    expect(panel, findsOneWidget);
    expect(inPanel(find.text('Solis has 3 chats')), findsOneWidget);
    final other = find.byWidgetPredicate((w) => w is PlaceLine && w.row.id == Who.unread);
    await t.ensureVisible(other);
    await t.tap(other);
    await t.pumpAndSettle();
    expect(panel, findsNothing);
    expect(s.open, Who.unread);
  }, variant: phone);

  testWidgets('it says who, where and with which model, and a tap copies', (t) async {
    final s = FakeStore()..open = Who.job, asked = <Map<String, String>>[];
    var model = 'claude-opus-5-6[1m]';
    s.answers['/one/talk'] = (q, _) {
      asked.add(q);
      return {
        'etag': 'e${asked.length}',
        'messages': [
          {'role': 'assistant', 'uuid': 'u${asked.length}', 'model': model, 'effort': 'high', 'blocks': <Object>[]},
          {'role': 'assistant', 'uuid': 'v${asked.length}', 'model': '<synthetic>', 'blocks': <Object>[]},
        ],
      };
    };
    await show(t, s, 1200);
    for (final w in [
      'demo-co/solis-oracle',
      'studio · fix-login · ready',
      'kim@studio',
      'main · w1:solis-job',
      'fix-login',
      'Opus 5.6 · high',
      'session-solis-job',
    ]) {
      expect(inPanel(find.text(w)), findsOneWidget, reason: w);
    }
    expect(asked, hasLength(1));
    // what it says next may come from another one; the Mac is asked only for what is new
    model = 'claude-sonnet-4-5-20250929';
    s.changeRow(Who.job, state: ChatState.working);
    await t.pump();
    s.changeRow(Who.job, state: ChatState.awake);
    await t.pumpAndSettle();
    expect(inPanel(find.text('Sonnet 4.5 · high')), findsOneWidget);
    expect((asked.length, asked.last['had'], asked.last['after']), (2, 'e1', 'v1'));

    final copied = <Object?>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      if (c.method == 'Clipboard.setData') copied.add((c.arguments as Map)['text']);
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await t.tap(inPanel(find.text('kim@studio')));
    await t.pump();
    expect(copied, ['kim@studio']);
    expect(find.text('Copied'), findsOneWidget);
    await t.pump(const Duration(seconds: 2));
    expect(find.text('Copied'), findsNothing);
  }, variant: phone);

  test('a model by its name', () {
    expect(
      [
        for (final m in ['claude-opus-5-6', 'claude-sonnet-4-20250514', 'claude-3-5-sonnet-20241022', 'other']) modelName(m),
      ],
      ['Opus 5.6', 'Sonnet 4', 'Sonnet 3.5', 'other'],
    );
  });

  testWidgets('what can be done is done once, and what went wrong is said there', (t) async {
    final s = FakeStore()..open = Who.asleep;
    await show(t, s, 1200);
    s.calls.clear();
    expect(inPanel(find.text('New worktree…')), findsNothing, reason: 'it sleeps');
    s
      ..wait = Completer()
      ..troubles['wake'] = const DoorTrouble(TroubleKind.refused, status: 409, message: 'it did not wake');
    await t.tap(inPanel(find.text('Wake')));
    await t.pump();
    expect(inPanel(find.text('Waking River…')), findsOneWidget);
    await t.tap(inPanel(find.text('Wake')));
    await t.pump();
    expect(s.calls, ['wake ${Who.asleep}']);
    s.wait!.complete();
    await t.pumpAndSettle();
    expect(inPanel(find.textContaining('it did not wake')), findsOneWidget);
    await t.tap(inPanel(find.text('Pin to the top')));
    await t.pumpAndSettle();
    expect(s.calls.last, 'pin ${Who.asleep} true');
    expect(inPanel(find.text('Unpin')), findsOneWidget);
  }, variant: phone);

  testWidgets('its mission stands there, and its canvas takes the place of the chat', (t) async {
    final s = FakeStore()..open = Who.job;
    s.pages
      ..['canvases'] = <String, Object?>{}
      ..['missions'] = {
        solis.id: {
          'title': 'A new door',
          'milestones': [
            {'title': 'Paint it', 'state': 'now'},
          ],
        },
      };
    await show(t, s, 1200);
    expect(inPanel(find.text('A new door')), findsOneWidget);
    await t.tap(inPanel(find.text('Solis’s canvas')));
    await t.pumpAndSettle();
    expect((s.open, t.widget<CanvasPage>(find.byType(CanvasPage)).of), (null, solis.id));
    // on a phone the sheet goes first, or from the menu of the chat
    size(t, 390);
    s.open = Who.job;
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('More'));
    await t.pumpAndSettle();
    await t.tap(find.text('Solis’s canvas'));
    await t.pumpAndSettle();
    expect(find.byType(CanvasPage), findsOneWidget);
    expect(t.takeException(), isNull);
  }, variant: phone);

  testWidgets('only a side job can be closed, and nothing is offered where the computer does not answer', (t) async {
    final s = FakeStore()..open = Who.job;
    await show(t, s, 1200);
    expect(inPanel(find.text('Close this worktree…')), findsOneWidget);
    s.open = Who.menu;
    await t.pumpAndSettle();
    expect(inPanel(find.text('New worktree…')), findsOneWidget);
    expect(inPanel(find.text('Close this worktree…')), findsNothing);
    s.open = Who.silent;
    await t.pump();
    expect(inPanel(find.text('New worktree…')), findsNothing);
    expect(inPanel(find.text('Let it sleep')), findsNothing);
  }, variant: phone);

  testWidgets('the menu of a chat has them too, and the details on a phone', (t) async {
    await show(t, FakeStore()..open = Who.job, 320);
    await t.tap(find.byTooltip('More'));
    await t.pumpAndSettle();
    for (final w in ['Pin to the top', 'Let it sleep', 'Copy its place', 'New worktree…', 'Close this worktree…']) {
      expect(find.text(w), findsOneWidget, reason: w);
    }
    await t.tap(find.text('Details'));
    await t.pumpAndSettle();
    expect(panel, findsOneWidget);
  }, variant: phone);

  testWidgets('everybody, with large words and in a small window', (t) async {
    for (final l in Lang.values) {
      lang = l;
      for (final width in [320.0, 1100.0]) {
        for (final id in [...FakeStore().rows.map((r) => r.id), 'nobody']) {
          final s = FakeStore()..open = id;
          await t.pumpWidget(const SizedBox());
          size(t, width);
          addTearDown(t.view.reset);
          await t.pumpWidget(
            MaterialApp(
              theme: appTheme(Brightness.dark),
              builder: (c, w) => MediaQuery(
                data: MediaQuery.of(c).copyWith(disableAnimations: true, textScaler: const TextScaler.linear(2)),
                child: w!,
              ),
              home: Scaffold(
                body: SizedBox(
                  width: width.clamp(0, 330),
                  child: DetailsPanel(store: s, id: id, onClose: () {}),
                ),
              ),
            ),
          );
          await t.pump();
          expect(t.takeException(), isNull, reason: '$l $width $id');
        }
      }
    }
  });

  group('a page', () {
    testWidgets('wide: it takes the place of the chat, nothing counts as read behind it, and the chat is back as it was', (t) async {
      final s = FakeStore()..open = Who.job;
      await show(t, s, 1200);
      await t.enterText(find.descendant(of: find.byType(ChatPage), matching: find.byType(TextField)), 'half');
      await goTo(t);
      expect((page.evaluate().length, s.open, panel.evaluate().length), (1, null, 0));
      expect(find.byType(ListPage), findsOneWidget);
      expect(find.byType(ChatPage), findsNothing);
      await t.tap(find.text('back'));
      await t.pumpAndSettle();
      expect((page.evaluate().length, s.open, panel.evaluate().length), (0, Who.job, 1));
      expect(find.text('half'), findsOneWidget);
      await goTo(t);
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      expect(s.open, Who.job);
      // the chat it came over can be picked as well
      await goTo(t);
      s.open = Who.job;
      await t.pumpAndSettle();
      expect(page, findsNothing);
      expect(find.byType(ChatPage), findsOneWidget);
    }, variant: desktop);

    testWidgets('narrow: it is pushed, and the swipe leads back to where one was', (t) async {
      final s = FakeStore();
      await show(t, s, 390);
      await goTo(t);
      expect(page, findsOneWidget);
      expect(find.byType(ListPage), findsNothing);
      await t.dragFrom(const Offset(2, 400), const Offset(350, 0));
      await t.pumpAndSettle();
      expect(page, findsNothing);
      expect(find.byType(ListPage), findsOneWidget);
      s.open = Who.job;
      await t.pumpAndSettle();
      await goTo(t);
      expect(page, findsOneWidget);
      await t.dragFrom(const Offset(2, 400), const Offset(350, 0));
      await t.pumpAndSettle();
      expect(s.open, Who.job);
      expect(find.byType(ChatPage), findsOneWidget);
    }, variant: phone);

    testWidgets(
      'the back button of Android leaves it, wide and narrow, and a page stays when the window changes',
      (t) async {
        final s = FakeStore()..open = Who.job;
        await show(t, s, 390);
        await t.enterText(find.byType(TextField), 'half');
        await goTo(t);
        size(t, 1000);
        await t.pumpAndSettle();
        expect(page, findsOneWidget);
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
        expect((page.evaluate().length, s.open), (0, Who.job));
        size(t, 390);
        await t.pumpAndSettle();
        await goTo(t);
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
        expect((page.evaluate().length, s.open), (0, Who.job));
        expect(t.takeException(), isNull);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );

    testWidgets('Escape takes what lies over the page first, and the page after it', (t) async {
      final s = FakeStore()..open = Who.job;
      await show(t, s, 1200);
      await goTo(t);
      unawaited(Navigator.of(t.element(page)).push<void>(MaterialPageRoute(builder: (_) => const Scaffold(body: Text('near')))));
      await t.pumpAndSettle();
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      expect((find.text('near').evaluate().length, page.evaluate().length, s.open), (0, 1, null));
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      expect((page.evaluate().length, s.open), (0, Who.job));
    }, variant: desktop);

    testWidgets('a chat that is opened from it: the one under it is not opened on the way, for nobody has read it', (t) async {
      for (final width in [390.0, 1000.0]) {
        final s = FakeStore()..open = Who.job;
        await t.pumpWidget(const SizedBox());
        await show(t, s, width);
        await goTo(t);
        s.calls.clear();
        goToChat(t.element(page), s, Who.menu);
        await t.pumpAndSettle();
        expect(s.calls.where((c) => c.startsWith('open')), ['open ${Who.menu}'], reason: '$width');
        expect((s.open, page.evaluate().length), (Who.menu, 0));
      }
    }, variant: phone);

    testWidgets('a room that lies over it opens its chats, and the page is still there afterwards', (t) async {
      final s = FakeStore();
      await show(t, s, 1000);
      await goTo(t);
      final root = Navigator.of(t.element(page), rootNavigator: true);
      unawaited(root.push<void>(MaterialPageRoute(builder: (_) => const SizedBox())).then((_) => s.open = null));
      await t.pumpAndSettle();
      s.open = Who.job;
      s.open = Who.menu;
      await t.pumpAndSettle();
      root.pop();
      await t.pumpAndSettle();
      expect(page, findsOneWidget);
    }, variant: phone);
  });

  testWidgets('before the Mac answers nobody knows the model; it is asked once as soon as it does', (t) async {
    final s = FakeStore()
      ..open = Who.job
      ..link = const Link(LinkState.offline);
    await show(t, s, 1200);
    s.answers['/one/talk'] = (_, _) => {
      'messages': [
        {'role': 'assistant', 'uuid': 'u', 'model': 'claude-opus-5-6', 'blocks': <Object>[]},
      ],
    };
    s.change(() => s.link = const Link(LinkState.online));
    await t.pumpAndSettle();
    expect(inPanel(find.text('Opus 5.6')), findsOneWidget);
    s.change(() {});
    await t.pumpAndSettle();
    expect(s.calls.where((c) => c == 'ask /one/talk'), hasLength(1));
  }, variant: phone);

  testWidgets('an answer that is none of what was asked breaks nothing', (t) async {
    for (final odd in <Object?>[
      null,
      'x',
      const <Object>[],
      const {'messages': 'x', 'etag': 3},
      const {
        'messages': [
          3,
          {'role': 'assistant', 'model': 4, 'blocks': 5},
        ],
      },
    ]) {
      final s = FakeStore()..open = Who.job;
      s.answers['/one/talk'] = (_, _) => odd;
      await t.pumpWidget(const SizedBox());
      await show(t, s, 1200);
      expect(t.takeException(), isNull, reason: '$odd');
      expect(inPanel(find.text('Model')), findsNothing);
    }
  }, variant: phone);

  testWidgets('the sheet goes as soon as another chat is opened, and that one is seen', (t) async {
    final s = FakeStore()..open = Who.job;
    s.answers
      ..['/one/unsaved'] = ((_, _) => {'files': 0, 'commits': 0})
      ..['/one/close'] = (_, _) => {'ok': true};
    await show(t, s, 390);
    await t.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.keyI);
    await t.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    await t.pumpAndSettle();
    final end = inPanel(find.text('Close this worktree…'));
    await t.ensureVisible(end);
    await t.tap(end);
    await t.pumpAndSettle();
    await t.tap(find.text('Close it now'));
    await t.pumpAndSettle();
    expect(s.open, Who.menu);
    expect(panel, findsNothing);
    expect(find.text('Close it now'), findsNothing);
    expect(find.byType(ChatPage).hitTestable(), findsOneWidget);
    expect(t.takeException(), isNull);
  }, variant: phone);

  testWidgets('every window, with large words: the list both ways, the head, and the menus', (t) async {
    for (final l in Lang.values) {
      lang = l;
      for (final width in [320.0, 390.0, 640.0, 1099.0, 1100.0]) {
        for (final isTree in [false, true]) {
          for (final id in [Who.job, Who.silent, null]) {
            final why = '$l $width $isTree $id', s = FakeStore()..open = id;
            s.pages
              ..['canvases'] = <String, Object?>{}
              ..['missions'] = <String, Object?>{};
            await t.pumpWidget(const SizedBox());
            await show(t, s, width, look: ListLook()..asTree = isTree, words: 2);
            expect(t.takeException(), isNull, reason: why);
            for (final more in find.byIcon(Icons.more_horiz).hitTestable().evaluate().toList()) {
              await t.tap(find.byWidget(more.widget));
              await t.pumpAndSettle();
              expect(t.takeException(), isNull, reason: '$why, its menu');
              await t.sendKeyEvent(LogicalKeyboardKey.escape);
              await t.pumpAndSettle();
            }
          }
        }
      }
    }
  }, variant: phone);

  testWidgets('everything one can press has a name for a screen reader, and room for a finger', (t) async {
    final reader = t.ensureSemantics();
    for (final width in [390.0, 800.0, 1200.0]) {
      for (final isTree in [false, true]) {
        final s = FakeStore()..open = width < 640 && isTree ? null : Who.job;
        s.pages
          ..['canvases'] = <String, Object?>{}
          ..['missions'] = <String, Object?>{};
        await t.pumpWidget(const SizedBox());
        await show(t, s, width, look: ListLook()..asTree = isTree);
        await expectLater(t, meetsGuideline(labeledTapTargetGuideline), reason: '$width $isTree');
        await expectLater(t, meetsGuideline(iOSTapTargetGuideline), reason: '$width $isTree');
      }
    }
    reader.dispose();
  }, variant: phone);

  testWidgets('one at work in a body without a pane, or of another agent, asks for no model', (t) async {
    final s = FakeStore();
    final r = s.row(Who.job)!, b = r.body;
    s.rows = [
      ChatRow(
        body: Body(
          id: b.id,
          session: b.session,
          target: '',
          user: 'kim',
          host: 'studio',
          hsession: 'main',
          pane: 'w1',
          title: '',
          agent: 'codex',
          status: 'idle',
          cwd: b.cwd,
        ),
        soul: r.soul,
        name: r.name,
        place: r.place,
        state: r.state,
      ),
    ];
    s.open = b.id;
    await show(t, s, 1200);
    expect(s.calls, isNot(contains('ask /one/talk')));
    expect(inPanel(find.text('Model')), findsNothing);
    expect(inPanel(find.text('Let it sleep')), findsNothing);
  });
}

class _Page extends StatelessWidget {
  const _Page();
  @override
  Widget build(BuildContext context) => Scaffold(
    key: const ValueKey('a page'),
    body: Center(
      child: TextButton(onPressed: () => Navigator.of(context).maybePop(), child: const Text('back')),
    ),
  );
}
