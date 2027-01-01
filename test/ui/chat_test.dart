import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart' hide Step, StepState;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oc_next/door/trouble.dart';
import 'package:oc_next/door/wire.dart' show Author, Work, DoingKind;
import 'package:oc_next/state/model.dart';
import 'package:oc_next/state/store.dart' show Conversation;
import 'package:oc_next/ui/bubble.dart';
import 'package:oc_next/ui/chat_page.dart';
import 'package:oc_next/ui/composer.dart';
import 'package:oc_next/ui/face.dart';
import 'package:oc_next/ui/theme.dart';
import 'package:oc_next/words.dart';

import '../support/fake_store.dart';

void main() {
  late FakeStore store;
  setUp(() {
    lang = Lang.en;
    store = FakeStore();
  });
  tearDown(() => store.dispose());

  Future<void> show(
    WidgetTester tester,
    String id, {
    Size size = const Size(800, 700),
    double words = 1,
    VoidCallback? onBack,
    bool canPick = false,
    Future<void> Function(Conversation)? onPick,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(Brightness.light),
        builder: (c, w) => MediaQuery(
          data: MediaQuery.of(c).copyWith(disableAnimations: true, textScaler: TextScaler.linear(words)),
          child: w!,
        ),
        home: ChatPage(store: store, id: id, onBack: onBack, onPick: onPick ?? (canPick ? (c) async => c.addFile('gate.png', pngWide, isPicture: true) : null)),
      ),
    );
    await tester.pump();
  }

  Bubble says(String id, String text, {Author by = Author.oracle, int minute = 0, String? name, Failure? failure}) =>
      Bubble(id: id, author: by, text: text, name: name, failure: failure, at: DateTime(2026, 12, 31, 10, minute));
  List<Bubble> many(int n, {String of = 'm'}) => [for (var i = 0; i < n; i++) says('$of$i', '$of number $i\n\nand a second line')];

  ScrollPosition at(WidgetTester tester) => tester
      .stateList<ScrollableState>(find.byType(Scrollable))
      .firstWhere((s) => s.position.axis == Axis.vertical && s.widget.controller is TalkScroll)
      .position;
  double left(WidgetTester tester) => at(tester).maxScrollExtent - at(tester).pixels;
  double top(WidgetTester tester, String words) => tester.getTopLeft(find.textContaining(words, findRichText: true).first).dy;
  Finder said(String words) => find.textContaining(words, findRichText: true);

  group('where one reads', () {
    late FakeConversation c;
    setUp(() => c = store.conversation(Who.job)..bubbles = many(30));

    testWidgets('it begins at the end and stays there while an answer grows and others come', (tester) async {
      await show(tester, Who.job);
      expect(at(tester).pixels, greaterThan(500));
      expect(left(tester), 0);
      c.change(() => c.bubbles = [...c.bubbles.take(29), says('m29', 'longer\n\n' * 12)]);
      await tester.pump();
      expect(left(tester), 0);
      c.change(() => c.bubbles = [...c.bubbles, says('new', 'the newest')]);
      await tester.pump();
      expect(left(tester), 0);
      expect(said('the newest').hitTestable(), findsOneWidget);
    });

    testWidgets('who reads further up is not pulled down, and a button leads to what came', (tester) async {
      await show(tester, Who.job);
      await tester.drag(find.byType(SingleChildScrollView).first, const Offset(0, 900));
      await tester.pumpAndSettle();
      final before = top(tester, 'm number 15');
      expect(find.text('New message'), findsNothing);
      c.change(() => c.bubbles = [...c.bubbles, says('new', 'the newest\n\n' * 5)]);
      await tester.pump();
      expect(top(tester, 'm number 15'), before);
      await tester.tap(find.text('New message'));
      await tester.pumpAndSettle();
      expect(left(tester), 0);
      expect(find.text('New message'), findsNothing);
      expect(find.byIcon(Icons.arrow_downward), findsNothing);
    });

    testWidgets('the smallest pull upwards lets go of the end', (tester) async {
      await show(tester, Who.job);
      await tester.drag(find.byType(SingleChildScrollView).first, const Offset(0, 40));
      await tester.pumpAndSettle();
      final before = top(tester, 'm number 28');
      expect(left(tester), greaterThan(4));
      c.change(() => c.bubbles = [...c.bubbles, says('new', 'the newest')]);
      await tester.pump();
      expect(top(tester, 'm number 28'), before);
    });

    testWidgets('the wheel of a mouse lets go of the end, too, and takes hold of it again', (tester) async {
      await show(tester, Who.job);
      final mouse = TestPointer(1, PointerDeviceKind.mouse)..hover(const Offset(400, 300));
      await tester.sendEventToBinding(mouse.scroll(const Offset(0, -300)));
      await tester.pump();
      final before = top(tester, 'm number 27');
      c.change(() => c.bubbles = [...c.bubbles, says('new', 'the newest')]);
      await tester.pump();
      expect(top(tester, 'm number 27'), before);
      await tester.sendEventToBinding(mouse.scroll(const Offset(0, 3000)));
      await tester.pump();
      c.change(() => c.bubbles = [...c.bubbles, says('new2', 'and one more')]);
      await tester.pump();
      expect(left(tester), 0);
    });

    testWidgets('older ones come near the top, and the same words stay under the eyes', (tester) async {
      c
        ..hasOlder = true
        ..older = many(20, of: 'old');
      await show(tester, Who.job);
      expect(store.calls.where((s) => s.startsWith('loadOlder')), isEmpty);
      at(tester).jumpTo(200);
      final before = top(tester, 'm number 2');
      await tester.pump();
      await tester.pump();
      expect(store.calls.where((s) => s.startsWith('loadOlder')), hasLength(1));
      expect(said('old number 19'), findsOneWidget);
      expect(top(tester, 'm number 2'), moreOrLessEquals(before, epsilon: 0.5));
    });

    testWidgets('what is sent is seen, also from further up', (tester) async {
      await show(tester, Who.job);
      at(tester).jumpTo(0);
      await tester.pump();
      await tester.enterText(find.byType(TextField), 'hello there');
      await tester.pump();
      await tester.tap(find.byIcon(Icons.arrow_upward));
      await tester.pump();
      await tester.pump();
      expect(store.calls, contains('send ${Who.job} hello there'));
      expect(left(tester), 0);
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, '');
    });

    testWidgets('a letter in the field builds no message again', (tester) async {
      await show(tester, Who.job);
      final before = tester.widgetList(find.byType(BubbleView)).toList();
      await tester.enterText(find.byType(TextField), 'h');
      await tester.pump();
      expect(listEquals(tester.widgetList(find.byType(BubbleView)).toList(), before), isTrue);
    });
  });

  test('runs, times and the line over what is new', () {
    final l = linesOf([
      says('a', '1', minute: 0),
      says('b', '2', minute: 5),
      says('c', '3', minute: 21),
      says('d', '4', minute: 22, by: Author.me),
      says('e', '5', minute: 23, by: Author.me),
    ], newFrom: 'e');
    expect([for (final x in l) x.stamp != null], [true, false, true, false, false]);
    expect([for (final x in l) (x.isFirst, x.isLast)], [(true, false), (false, true), (true, true), (true, true), (true, true)]);
    expect([for (final x in l) x.isNew], [false, false, false, false, true]);
    final now = DateTime(2027, 1, 1, 9);
    expect(dayWords(DateTime(2027, 1, 1, 8, 5), now: now), 'Today 08:05');
    expect(dayWords(DateTime(2026, 12, 31, 23, 59), now: now), 'Yesterday 23:59');
    expect(dayWords(DateTime(2026, 12, 21, 14, 5), now: now), '21 Dec 14:05');
    lang = Lang.th;
    expect(dayWords(DateTime(2026, 12, 21, 14, 5), now: now), '21 ธ.ค. 14:05');
  });

  testWidgets('everybody can be shown, on a small phone and with large Thai words', (tester) async {
    for (final l in Lang.values) {
      lang = l;
      for (final (size, words) in [(const Size(320, 568), 2.0), (const Size(390, 844), 1.0), (const Size(1200, 800), 1.0)]) {
        for (final id in [...store.rows.map((r) => r.id), 'nobody']) {
          await show(tester, id, size: size, words: words, onBack: () {});
          expect(tester.takeException(), isNull, reason: '$id $size $l');
          expect(find.byType(Composer), findsOneWidget);
        }
      }
    }
  });

  testWidgets('the head says who, where and what it does', (tester) async {
    var isBack = false;
    await show(tester, Who.working, onBack: () => isBack = true);
    expect(find.text('River'), findsOneWidget);
    expect(find.text('studio'), findsOneWidget);
    expect(find.text(' · Runs flutter test'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_back_ios_new));
    expect(isBack, isTrue);
  });

  testWidgets('the place in the head is cut only when there is no room for it', (tester) async {
    // (the letters of a test are twice as wide as real ones)
    await show(tester, Who.job, size: const Size(560, 844), onBack: () {});
    bool isCut(String words) => tester.renderObject<RenderParagraph>(find.text(words)).didExceedMaxLines;
    expect(isCut('studio · fix-login'), isFalse);
    expect(isCut(' · ready'), isFalse);
  });

  testWidgets('over the list, the head counts the others that wait, and leads to them', (tester) async {
    var backs = 0;
    Finder others(String words) => find.bySemanticsLabel(words);
    await show(tester, Who.working);
    expect(others('2 others wait for you'), findsNothing);
    await show(tester, Who.working, onBack: () => backs++);
    await tester.tap(others('2 others wait for you'));
    // the first of them opens at once: in the list it might be hidden by a chosen computer, a search or further up
    expect((backs, store.open), (0, store.listing().needs.first.id));
    await show(tester, Who.menu, onBack: () => backs++);
    await tester.tap(others('1 other waits for you'));
    expect((backs, store.open), (0, Who.approval));
    store.changeRow(Who.approval, state: ChatState.awake);
    await tester.pump();
    expect(find.byIcon(Icons.back_hand), findsNothing);
  });

  testWidgets('words of another agent are one quiet line that opens', (tester) async {
    store.conversation(Who.job).bubbles = [says('a', 'I have **numbers**\n\n- one\n- two', by: Author.me, name: 'River')];
    await show(tester, Who.job);
    expect(find.text('River  I have numbers one two'), findsOneWidget);
    expect(find.text('one', findRichText: true), findsNothing);
    await tester.tap(find.text('River  I have numbers one two'));
    await tester.pump();
    expect(find.text('River'), findsOneWidget);
    expect(find.text('one', findRichText: true), findsOneWidget);
  });

  testWidgets('steps are one line; open, each shows what went in and what came out, and the line stays under the finger', (tester) async {
    final done = Bubble(
      id: 'x',
      author: Author.oracle,
      text: 'done',
      took: const Duration(seconds: 29),
      steps: const [
        Step(id: '1', kind: StepKind.tool, tool: 'Bash', title: 'ls', input: 'ls -l', output: 'gate.txt'),
        Step(id: '2', kind: StepKind.tool, tool: 'Edit', title: 'a.dart', state: StepState.failed, output: 'not found'),
        Step(id: '3', kind: StepKind.tool, tool: 'Bash', title: 'rm a', state: StepState.denied),
      ],
    );
    store.conversation(Who.job).bubbles = [...many(20), done];
    await show(tester, Who.job);
    final fold = find.text('Worked 29 s · 3 steps · 1 not allowed'), before = tester.getTopLeft(fold).dy;
    expect(find.text('1 failed'), findsOneWidget);
    expect(find.text('Ran ls'), findsNothing);
    await tester.tap(fold);
    await tester.pump();
    expect(tester.getTopLeft(fold).dy, before);
    expect(find.text('Not allowed: rm a'), findsOneWidget);
    await tester.ensureVisible(find.text('Ran ls'));
    await tester.pump();
    await tester.tap(find.text('Ran ls'));
    await tester.pump();
    expect(find.text('ls -l'), findsOneWidget);
    expect(find.text('gate.txt'), findsOneWidget);
    await tester.ensureVisible(fold);
    await tester.pump();
    await tester.tap(fold);
    await tester.pump();
    expect(left(tester), 0);
  });

  testWidgets('while it works: its plan, what it does now, and a ring; none of it turns when its computer is silent', (tester) async {
    await show(tester, Who.working);
    expect(find.text('1 / 3'), findsOneWidget);
    expect(find.text('7 steps so far'), findsOneWidget);
    expect(find.text('Runs flutter test'), findsOneWidget);
    await show(tester, Who.silent);
    expect(tester.widgetList<SpinArc>(find.byType(SpinArc)).every((a) => a.isStill), isTrue);
    expect(find.byType(SpinArc), findsWidgets);
  });

  testWidgets('a failure says what happened and gives the words back; with talk after it, it is one line', (tester) async {
    await show(tester, Who.failed);
    expect(find.text('Usage limit reached'), findsOneWidget);
    await tester.tap(find.text('Write my message again'));
    await tester.pump();
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'How far are you?');
    final c = store.conversation(Who.failed);
    c.change(() => c.bubbles = [...c.bubbles, says('z', 'again', by: Author.me)]);
    await tester.pump();
    expect(find.text('Usage limit reached'), findsOneWidget);
    expect(find.byType(FailureCard), findsNothing);
  });

  testWidgets('the old words are offered only while the field is empty', (tester) async {
    await show(tester, Who.failed);
    await tester.enterText(find.byType(TextField), 'new');
    await tester.pump();
    expect(find.text('Usage limit reached'), findsOneWidget);
    expect(find.text('Write my message again'), findsNothing);
    await tester.enterText(find.byType(TextField), '');
    await tester.pump();
    expect(find.text('Write my message again'), findsOneWidget);
  });

  testWidgets('what was not sent can be sent again or removed', (tester) async {
    await show(tester, Who.unread);
    expect(find.text('Not sent'), findsOneWidget);
    await tester.tap(find.text('Send again'));
    await tester.pump();
    expect(store.calls, contains('sendAgain ${Who.unread} ${Who.unread}-lost'));
    expect(find.text('Not sent'), findsNothing);
    final c = store.conversation(Who.unread)..sendsAs = Delivery.notSent;
    await tester.enterText(find.byType(TextField), 'lost words');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.arrow_upward));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove'));
    await tester.pump();
    expect(c.bubbles.any((b) => b.text == 'lost words'), isFalse);
  });

  testWidgets('a picture is fetched when it is seen, opens large, and one that failed can be tried again', (tester) async {
    final c = store.conversation(Who.job);
    Bubble shot(String src) => Bubble(
      id: src,
      author: Author.oracle,
      files: [Attached(name: src, src: src, isPicture: true)],
    );
    c.bubbles = [shot('tall.png'), ...many(20), shot('wide.png')];
    await show(tester, Who.job);
    await tester.pump();
    expect(store.calls, ['picture wide.png']);
    await tester.tap(find.byType(Picture).last);
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsNothing);
    store.troubles['picture'] = DoorTrouble.noConnection;
    at(tester).jumpTo(0);
    await tester.pump();
    await tester.pump();
    expect(find.text('No picture. Tap to try again'), findsOneWidget);
    await tester.tap(find.text('No picture. Tap to try again'));
    await tester.pump();
    await tester.pump();
    expect(store.calls.where((s) => s == 'picture tall.png'), hasLength(2));
    expect(find.text('No picture. Tap to try again'), findsNothing);
  });

  testWidgets('the ask stands in the chat, and its answer goes out', (tester) async {
    await show(tester, Who.approval);
    expect(find.text('Homekeeper waits for your answer'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 510));
    await tester.tap(find.text('Allow'));
    await tester.pump();
    expect(store.calls, contains('answer ${Who.approval} Allow'));
    await tester.pump();
    expect(find.text('Allow'), findsNothing);
    expect(find.text('To Homekeeper at attic ada'), findsOneWidget);
  });

  group('the text field', () {
    TextEditingController words(WidgetTester tester) => tester.widget<TextField>(find.byType(TextField)).controller!;
    List<String> sent() => store.calls.where((c) => c.startsWith('send ')).toList();

    testWidgets('Enter sends, Shift+Enter is a new line, and neither while an input method is composing', (tester) async {
      await show(tester, Who.job);
      await tester.enterText(find.byType(TextField), 'one');
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      expect(words(tester).text, 'one\n');
      expect(sent(), isEmpty);
      tester.testTextInput.updateEditingValue(
        const TextEditingValue(text: 'สวัส', selection: TextSelection.collapsed(offset: 4), composing: TextRange(start: 0, end: 4)),
      );
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(sent(), isEmpty);
      tester.testTextInput.updateEditingValue(const TextEditingValue(text: 'สวัสดี', selection: TextSelection.collapsed(offset: 6)));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(sent(), ['send ${Who.job} สวัสดี']);
      expect(words(tester).text, '');
    }, variant: TargetPlatformVariant.desktop());

    testWidgets('on Android Enter is a new line', (tester) async {
      await show(tester, Who.job);
      await tester.enterText(find.byType(TextField), 'one');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(sent(), isEmpty);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));

    testWidgets('empty words are not sent', (tester) async {
      await show(tester, Who.job);
      await tester.enterText(find.byType(TextField), '  \n ');
      await tester.pump();
      await tester.tap(find.byIcon(Icons.arrow_upward));
      expect(sent(), isEmpty);
    });

    testWidgets('it grows to eight lines and not further', (tester) async {
      await show(tester, Who.job, size: const Size(800, 1200));
      double tall() => tester.getSize(find.byType(TextField)).height;
      final one = tall();
      await tester.enterText(find.byType(TextField), 'a\nb\nc');
      await tester.pump();
      expect(tall(), greaterThan(one * 1.8));
      await tester.enterText(find.byType(TextField), List.filled(8, 'a').join('\n'));
      await tester.pump();
      final eight = tall();
      await tester.enterText(find.byType(TextField), List.filled(20, 'a').join('\n'));
      await tester.pump();
      expect(tall(), eight);
    });

    testWidgets('while it works it can be stopped, and something can still be sent', (tester) async {
      await show(tester, Who.working);
      expect(find.byIcon(Icons.arrow_upward), findsNothing);
      await tester.enterText(find.byType(TextField), 'wait');
      await tester.pump();
      expect(find.byIcon(Icons.arrow_upward), findsOneWidget);
      await tester.tap(find.byIcon(Icons.stop));
      await tester.pump();
      expect(store.calls, contains('interrupt ${Who.working}'));
      await tester.pump();
      expect(find.byIcon(Icons.stop), findsNothing);
    });

    testWidgets('files: the + only when somebody can pick, each can be removed, and one alone can be sent', (tester) async {
      await show(tester, Who.job);
      expect(find.byIcon(Icons.add), findsNothing);
      await show(tester, Who.job, canPick: true);
      await tester.tap(find.byIcon(Icons.add));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.close));
      await tester.pump();
      expect(store.conversation(Who.job).files, isEmpty);
      await tester.tap(find.byIcon(Icons.add));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.arrow_upward));
      await tester.pump();
      expect(sent(), hasLength(1));
    });

    testWidgets('its words stand in the middle of the + and the button to send', (tester) async {
      for (final size in [0.8, 1.0, 1.5, 2.0]) {
        store.conversation(Who.job).draft = '';
        await tester.pumpWidget(const SizedBox());
        await show(tester, Who.job, words: size, canPick: true);
        final hint = tester.getCenter(find.textContaining('To Solis')).dy;
        expect(tester.getCenter(find.byIcon(Icons.add)).dy, closeTo(hint, 0.6), reason: '$size');
        expect(tester.getCenter(find.byIcon(Icons.arrow_upward)).dy, closeTo(hint, 0.6), reason: '$size');
        await tester.enterText(find.byType(TextField), 'a');
        await tester.pump();
        expect(tester.getCenter(find.byType(EditableText)).dy, closeTo(hint, 0.6), reason: '$size');
      }
    }, variant: TargetPlatformVariant.all());

    testWidgets('when nothing could be picked it says so, until it is closed or works', (tester) async {
      var isShut = true;
      await show(tester, Who.job, onPick: (_) async => isShut ? throw PlatformException(code: 'photo_access_denied') : null);
      await tester.tap(find.byIcon(Icons.add));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.textContaining('No picture was added'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      expect(find.textContaining('No picture was added'), findsNothing);
      await tester.tap(find.byIcon(Icons.add));
      await tester.pumpAndSettle();
      isShut = false;
      await tester.tap(find.byIcon(Icons.add));
      await tester.pumpAndSettle();
      expect(find.textContaining('No picture was added'), findsNothing);
    });

    testWidgets('many files: the wheel reaches the last one', (tester) async {
      final c = store.conversation(Who.job);
      for (var i = 0; i < 9; i++) {
        c.addFile('notes-$i.pdf', pngWide, isPicture: false);
      }
      await show(tester, Who.job);
      final before = tester.getTopLeft(find.text('notes-8.pdf')).dx;
      final mouse = TestPointer(1, PointerDeviceKind.mouse)..hover(tester.getCenter(find.text('notes-1.pdf')));
      await tester.sendEventToBinding(mouse.scroll(const Offset(0, 300)));
      await tester.pump();
      expect(tester.getTopLeft(find.text('notes-8.pdf')).dx, before - 300);
    }, variant: TargetPlatformVariant.desktop());

    testWidgets('it says what is wrong, and where the words go', (tester) async {
      await show(tester, Who.asleep);
      expect(find.text('Wake River at attic'), findsOneWidget);
      final c = store.conversation(Who.asleep);
      c.change(() => c.problem = 'That file is too large.');
      await tester.pump();
      await tester.tap(find.byIcon(Icons.close));
      await tester.pump();
      expect(c.problem, isNull);
      expect(find.text('That file is too large.'), findsNothing);
      store.change(() => store.link = const Link(LinkState.offline, DoorTrouble.noConnection));
      await tester.pump();
      expect(find.textContaining('No connection to your Mac'), findsOneWidget);
    });
  });

  testWidgets('in an empty chat that was read, a problem stands at the field and not instead of the chat', (tester) async {
    final c = store.conversation(Who.empty);
    await show(tester, Who.empty);
    c.change(() => c.problem = 'One message takes up to 10 files');
    await tester.pump();
    expect(find.text('This chat could not be opened'), findsNothing);
    expect(find.text('Nothing was said in this chat yet'), findsOneWidget);
    expect(find.text('One message takes up to 10 files'), findsOneWidget);
  });

  testWidgets('nothing to show: it is on its way, could not be read, or nothing was said', (tester) async {
    final c = store.conversation(Who.empty)..isLoading = true;
    await show(tester, Who.empty);
    expect(find.text('Opening the chat'), findsNothing);
    await tester.pump(const Duration(milliseconds: 450));
    expect(find.text('Opening the chat'), findsOneWidget);
    // (a chat that was not read is still loading)
    c.change(() => c.problem = 'it cannot be read');
    await tester.pump();
    await tester.tap(find.text('Try again'));
    expect(store.calls, contains('refresh'));
    c.change(() {
      c.isLoading = false;
      c.problem = null;
    });
    await tester.pump();
    expect(find.text('Nothing was said in this chat yet'), findsOneWidget);
    c.change(() => c.work = const Work(kind: DoingKind.think));
    await tester.pump();
    expect(find.text('Thinks'), findsOneWidget);
  });

  for (final has in [true, false]) {
    testWidgets(
      'on an iPad ${has ? 'with' : 'without'} real keys one ${has ? 'writes at once' : 'sees the chat first'}',
      (tester) async {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('oc-next/device'), (_) async => has);
        await show(tester, Who.working);
        await tester.pump();
        expect(tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus, has);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );
  }
}
