import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oc_next/door/trouble.dart';
import 'package:oc_next/state/model.dart';
import 'package:oc_next/ui/chat_page.dart';
import 'package:oc_next/ui/composer.dart';
import 'package:oc_next/ui/home.dart';
import 'package:oc_next/ui/list_page.dart';
import 'package:oc_next/ui/theme.dart';
import 'package:oc_next/words.dart';

import '../support/fake_store.dart';

/// A chat that can tell whether it is still the same one.
class _Chat extends StatefulWidget {
  const _Chat(this.id, this.onBack);
  final String id;
  final VoidCallback? onBack;
  @override
  State<_Chat> createState() => _ChatState();
}

class _ChatState extends State<_Chat> {
  int taps = 0;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      if (widget.onBack != null) BackButton(onPressed: widget.onBack),
      TextButton(onPressed: () => setState(() => taps++), child: Text('chat ${widget.id} $taps')),
    ],
  );
}

void main() {
  setUp(() => lang = Lang.en);
  final desktop = TargetPlatformVariant.only(TargetPlatform.macOS), phone = TargetPlatformVariant.only(TargetPlatform.iOS);

  void size(WidgetTester t, double width, [double height = 900]) => t.view
    ..physicalSize = Size(width, height)
    ..devicePixelRatio = 1;

  Future<void> show(
    WidgetTester t,
    FakeStore s,
    double width, {
    VoidCallback? onDisconnect,
    VoidCallback? onPairAgain,
    Widget Function(String id, VoidCallback? onBack)? chat,
    double words = 1,
    void Function(Lang?)? onLang,
    void Function(ThemeMode)? onTheme,
  }) async {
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
          onDisconnect: onDisconnect ?? () {},
          onPairAgain: onPairAgain,
          onLang: onLang,
          onTheme: onTheme,
          chat: (_, id, ways) => chat?.call(id, ways.onBack) ?? _Chat(id, ways.onBack),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> keys(WidgetTester t, LogicalKeyboardKey key, {LogicalKeyboardKey? held}) async {
    if (held != null) await t.sendKeyDownEvent(held);
    await t.sendKeyEvent(key);
    if (held != null) await t.sendKeyUpEvent(held);
    await t.pumpAndSettle();
  }

  /// to the chat above or below, as Apple's systems have it
  Future<void> step(WidgetTester t, LogicalKeyboardKey arrow) async {
    await t.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    await keys(t, arrow, held: LogicalKeyboardKey.altLeft);
    await t.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
  }

  double listWidth(WidgetTester t) => t.getSize(find.byType(ListPage)).width;
  Finder chat(String id, [int taps = 0]) => find.text('chat $id $taps');

  testWidgets('narrow: one after the other, and back by its button and the swipe of the system', (t) async {
    final s = FakeStore();
    await show(t, s, 390);
    expect(find.text('Chats'), findsOneWidget);
    s.open = Who.working;
    await t.pumpAndSettle();
    expect(chat(Who.working), findsOneWidget);
    expect(find.byType(ListPage), findsNothing);
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    expect(s.open, isNull);
    expect(find.byType(ListPage), findsOneWidget);
    s.open = Who.working;
    await t.pumpAndSettle();
    await t.dragFrom(const Offset(2, 400), const Offset(350, 0));
    await t.pumpAndSettle();
    expect(s.open, isNull);
    expect(chat(Who.working), findsNothing);
  }, variant: phone);

  testWidgets('narrow: the back button of Android closes the chat, not the app', (t) async {
    final s = FakeStore()..open = Who.working;
    await show(t, s, 390);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(s.open, isNull);
    expect(find.byType(ListPage), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('a chat opened again while the last one slides away stays open', (t) async {
    final s = FakeStore()..open = Who.working;
    await show(t, s, 390);
    s.open = null;
    await t.pump();
    await t.pump(const Duration(milliseconds: 50));
    s.open = Who.working;
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(s.open, Who.working);
    expect(chat(Who.working), findsOneWidget);
  }, variant: phone);

  testWidgets('wide: side by side, as wide as there is room', (t) async {
    final s = FakeStore();
    await show(t, s, 639);
    expect(listWidth(t), 639);
    size(t, 660);
    await t.pumpAndSettle();
    expect(listWidth(t), 300);
    expect(find.text('Pick a chat from the list'), findsOneWidget);
    size(t, 1000);
    await t.pumpAndSettle();
    expect(listWidth(t), 340);
    s.open = Who.working;
    await t.pumpAndSettle();
    expect(find.byType(BackButton), findsNothing);
    expect(find.byKey(const ValueKey('edge')), findsNothing);
  }, variant: phone);

  testWidgets('a chat and the list stay what they were when the window changes its width', (t) async {
    final s = FakeStore()..open = Who.working;
    await show(t, s, 1000);
    await t.enterText(find.byType(TextField), 'solis');
    await t.tap(chat(Who.working));
    await t.pumpAndSettle();
    size(t, 390);
    await t.pumpAndSettle();
    expect(chat(Who.working, 1), findsOneWidget);
    size(t, 1000);
    await t.pumpAndSettle();
    expect(chat(Who.working, 1), findsOneWidget);
    expect(find.text('solis'), findsOneWidget);
    expect(s.open, Who.working);
    expect(t.takeException(), isNull);
  }, variant: phone);

  testWidgets('the edge can be dragged between 280 and 520', (t) async {
    await show(t, FakeStore(), 1200);
    final edge = find.byKey(const ValueKey('edge'));
    Future<void> drag(double by) async {
      await t.drag(edge, Offset(by, 0), kind: PointerDeviceKind.mouse);
      await t.pumpAndSettle();
    }

    await drag(100);
    expect(listWidth(t), closeTo(440, 5));
    await drag(500);
    expect(listWidth(t), 520);
    await drag(-500);
    expect(listWidth(t), 280);
  }, variant: desktop);

  testWidgets('the one that is gone says so', (t) async {
    final s = FakeStore()..open = Who.working;
    await show(t, s, 390);
    s.change(() => s.rows = s.rows.where((r) => r.id != Who.working).toList());
    await t.pumpAndSettle();
    expect(find.text('This chat is not there any more'), findsOneWidget);
    await t.tap(find.text('Show all chats'));
    await t.pumpAndSettle();
    expect(s.open, isNull);
  });

  testWidgets('keys: from chat to chat, to the search, and back', (t) async {
    final s = FakeStore();
    await show(t, s, 1000);
    await step(t, LogicalKeyboardKey.arrowDown);
    expect(s.open, Who.menu);
    await step(t, LogicalKeyboardKey.arrowDown);
    expect(s.open, Who.approval);
    await step(t, LogicalKeyboardKey.arrowUp);
    await step(t, LogicalKeyboardKey.arrowUp);
    expect(s.open, Who.menu);
    await keys(t, LogicalKeyboardKey.escape);
    expect(s.open, Who.menu, reason: 'beside the list there is nothing to go back to');

    size(t, 500);
    await t.pumpAndSettle();
    await keys(t, LogicalKeyboardKey.escape);
    expect(s.open, isNull);
    s.open = Who.working;
    await t.pumpAndSettle();
    await keys(t, LogicalKeyboardKey.keyK, held: LogicalKeyboardKey.metaLeft);
    expect(s.open, isNull);
    expect(t.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus, isTrue);
  }, variant: desktop);

  testWidgets('the chat one steps to is brought into sight', (t) async {
    final s = FakeStore();
    await show(t, s, 1000);
    size(t, 1000, 420);
    await t.pumpAndSettle();
    for (var i = 0; i < 7; i++) {
      await step(t, LogicalKeyboardKey.arrowDown);
    }
    expect(s.open, Who.asleep);
    expect(find.text('You: good night').hitTestable(), findsOneWidget);
  }, variant: desktop);

  testWidgets('a phone rests when nobody looks, and comes back once', (t) async {
    final s = FakeStore();
    await show(t, s, 390);
    for (final l in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
      t.binding.handleAppLifecycleStateChanged(l);
    }
    expect(s.calls, ['rest']);
    for (final l in [AppLifecycleState.hidden, AppLifecycleState.inactive]) {
      t.binding.handleAppLifecycleStateChanged(l);
    }
    expect(s.calls, ['rest']);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(s.calls, ['rest', 'comeBack']);
  }, variant: phone);

  testWidgets('a window on a desktop goes on without the keyboard, and is back as soon as it is seen', (t) async {
    final s = FakeStore();
    await show(t, s, 1000);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    expect(s.calls, isEmpty);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    expect(s.calls, ['rest', 'comeBack']);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(s.calls, ['rest', 'comeBack']);
  }, variant: desktop);

  testWidgets('with ⌥ and an arrow one moves in the words, and the chat stays', (t) async {
    final s = FakeStore()..open = Who.working;
    await show(
      t,
      s,
      1000,
      chat: (id, back) => ChatPage(key: ValueKey(id), store: s, id: id, onBack: back),
    );
    final field = find.descendant(of: find.byType(ChatPage), matching: find.byType(TextField));
    await t.tap(field);
    await t.enterText(field, 'one\ntwo');
    await t.pumpAndSettle();
    await keys(t, LogicalKeyboardKey.arrowUp, held: LogicalKeyboardKey.altLeft);
    expect(s.open, Who.working);
    expect(t.widget<TextField>(field).controller!.selection.extentOffset, lessThan(7));
    await step(t, LogicalKeyboardKey.arrowUp);
    expect(s.open, isNot(Who.working));
  }, variant: desktop);

  testWidgets('elsewhere than on Apple, alt and an arrow go from chat to chat', (t) async {
    final s = FakeStore();
    await show(t, s, 1000);
    await keys(t, LogicalKeyboardKey.arrowDown, held: LogicalKeyboardKey.altLeft);
    expect(s.open, Who.menu);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('to pair again is not to disconnect, and is offered only where somebody can do it', (t) async {
    final s = FakeStore()..link = const Link(LinkState.offline, DoorTrouble(TroubleKind.unpaired));
    var left = 0, pairs = 0;
    await show(t, s, 390, onDisconnect: () => left++, onPairAgain: () => pairs++);
    await t.tap(find.text('Pair again'));
    expect((left, pairs), (0, 1));
    await show(t, s, 390, onDisconnect: () => left++);
    expect(find.textContaining('does not know this device'), findsOneWidget);
    expect(find.text('Pair again'), findsNothing);
  });

  testWidgets('with large words, over a keyboard, with trouble and a long draft, one can still write', (t) async {
    for (final l in Lang.values) {
      for (final (size, words, keyboard) in [
        (const Size(320, 568), 2.0, 0.0),
        (const Size(320, 568), 1.5, 253.0),
        (const Size(320, 568), 2.0, 253.0),
        (const Size(390, 844), 2.0, 336.0),
        (const Size(667, 375), 1.0, 200.0),
      ]) {
        for (final trouble in [TroubleKind.unpaired, TroubleKind.noConnection, null]) {
          lang = l;
          final why = '$l $size $words $keyboard $trouble', s = FakeStore()..open = Who.job;
          if (trouble != null) s.link = Link(LinkState.offline, DoorTrouble(trouble));
          s.conversation(Who.job)
            ..draft = List.filled(10, 'ที่นี่มีผู้ใหญ่อยู่').join('\n')
            ..addFile('gate.png', pngWide, isPicture: true);
          await t.pumpWidget(const SizedBox());
          await show(
            t,
            s,
            size.width,
            words: words,
            chat: (id, back) => ChatPage(key: ValueKey(id), store: s, id: id, onBack: back),
          );
          t.view
            ..physicalSize = size
            ..viewInsets = FakeViewPadding(bottom: keyboard);
          await t.pumpAndSettle();
          expect(t.takeException(), isNull, reason: why);
          final send = find.byIcon(Icons.arrow_upward);
          expect(send.hitTestable(), findsOneWidget, reason: why);
          expect(t.getBottomLeft(send).dy, lessThan(size.height - keyboard), reason: why);
          expect(
            t.getSize(find.descendant(of: find.byType(Composer), matching: find.byType(TextField))).height,
            lessThan((size.height - keyboard) * 0.36),
            reason: why,
          );
        }
      }
    }
  }, variant: phone);

  testWidgets('beside the list, too, the chat ends where the keyboard begins', (t) async {
    final s = FakeStore()..open = Who.job;
    await show(
      t,
      s,
      1000,
      chat: (id, back) => ChatPage(key: ValueKey(id), store: s, id: id, onBack: back),
    );
    t.view.viewInsets = const FakeViewPadding(bottom: 300);
    await t.pumpAndSettle();
    expect(t.getBottomLeft(find.byType(Composer)).dy, 900 - 300 - 8);
  }, variant: phone);

  testWidgets('another language reaches the list and the chat, and what was searched stays', (t) async {
    final s = FakeStore()..open = Who.job;
    Widget chat(String id, VoidCallback? back) => ChatPage(key: ValueKey(id), store: s, id: id, onBack: back);
    await show(t, s, 1000, chat: chat);
    await t.enterText(find.descendant(of: find.byType(ListPage), matching: find.byType(TextField)), 'night');
    await t.pumpAndSettle();
    expect(find.text('To Solis at studio · fix-login'), findsOneWidget);
    lang = Lang.th;
    await show(t, s, 1000, chat: chat);
    expect(find.text('ถึง Solis ที่ studio · fix-login'), findsOneWidget);
    expect(find.text('จุดเริ่มต้นของแชท'), findsOneWidget);
    expect(find.text('คุณ: good night'), findsOneWidget);
    expect(find.text('night'), findsOneWidget);
  });

  for (final width in [390.0, 1000.0]) {
    testWidgets('settings at $width: the Mac, the language, the look, and a question before it is left', (t) async {
      final said = <Object?>[];
      var left = 0;
      await show(
        t,
        FakeStore(),
        width,
        onDisconnect: () => left++,
        onTheme: said.add,
        onLang: (l) {
          said.add(l);
          lang = l ?? Lang.en;
        },
      );
      await t.tap(find.byIcon(Icons.settings_outlined));
      await t.pumpAndSettle();
      expect(find.text('Oracle One v26.12.31'), findsOneWidget);
      await t.tap(find.text('Dark'));
      await t.tap(find.text('ไทย'));
      await t.pumpAndSettle();
      expect(said, [ThemeMode.dark, Lang.th]);
      expect(find.text('ตั้งค่า'), findsOneWidget);
      await t.tap(find.text('English'));
      await t.pumpAndSettle();
      await t.tap(find.text('Disconnect…'));
      await t.pumpAndSettle();
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(left, 0);
      await t.tap(find.text('Disconnect…'));
      await t.pumpAndSettle();
      await t.tap(find.text('Disconnect'));
      await t.pumpAndSettle();
      expect(left, 1);
      expect(find.byType(Settings), findsNothing);
    });
  }
}
