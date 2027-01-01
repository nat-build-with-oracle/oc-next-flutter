import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oc_next/door/wire.dart' show Approval;
import 'package:oc_next/state/model.dart';
import 'package:oc_next/ui/ask_view.dart';
import 'package:oc_next/ui/parts.dart';
import 'package:oc_next/ui/theme.dart';
import 'package:oc_next/words.dart';

import '../support/fake_store.dart';

void main() {
  final said = <AskAnswer>[];
  Completer<void>? wait;
  setUp(() {
    lang = Lang.en;
    said.clear();
    wait = null;
  });

  Future<void> show(WidgetTester tester, AskCard card, {bool isOff = false, bool isReady = true, double above = 0}) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(Brightness.light),
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                SizedBox(height: above),
                AskView(
                  card,
                  look: solis,
                  place: 'studio',
                  isOff: isOff,
                  onAnswer: (a) async {
                    said.add(a);
                    await wait?.future;
                  },
                ),
                const SizedBox(height: 3000),
              ],
            ),
          ),
        ),
      ),
    );
    if (isReady) await tester.pump(const Duration(milliseconds: 510));
  }

  Future<void> tap(WidgetTester tester, String words) async {
    await tester.ensureVisible(find.text(words));
    await tester.pump();
    await tester.tap(find.text(words));
    await tester.pump();
    await tester.pump();
  }

  AskCard wants(String detail, {String id = 'a', String tool = 'Bash'}) => AskCard(
    id: id,
    kind: AskKind.approval,
    chat: 'x',
    tool: tool,
    detail: detail,
    approval: Approval(id: id, tool: tool, at: 0),
  );

  testWidgets('for half a second nobody can have read it: a press does nothing', (tester) async {
    await show(tester, approvalAsk(), isReady: false);
    await tester.pump(const Duration(milliseconds: 400));
    await tap(tester, 'Allow');
    await tap(tester, 'Deny with a reason');
    expect(said, isEmpty);
    expect(find.byType(TextField), findsNothing);
    await tester.pump(const Duration(milliseconds: 110));
    await tap(tester, 'Allow');
    expect((said.single as Allow).always, isFalse);
  });

  testWidgets('another card that slides under the finger is deaf again', (tester) async {
    await show(tester, wants('ls', id: 'a'));
    await show(tester, wants('rm -r build', id: 'b'), isReady: false);
    await tap(tester, 'Allow');
    expect(said, isEmpty);
    await tester.pump(const Duration(milliseconds: 510));
    await tap(tester, 'Allow');
    expect(said, hasLength(1));
  });

  testWidgets('always, and a no with its reason', (tester) async {
    await show(tester, approvalAsk());
    await tap(tester, 'Always allow commands in this chat');
    expect((said.single as Allow).always, isTrue);
    await tap(tester, 'Deny with a reason');
    await tester.enterText(find.byType(TextField), '  keep it  ');
    await tester.pump(const Duration(milliseconds: 510));
    await tap(tester, 'Deny');
    expect((said.last as Deny).reason, 'keep it');
  });

  testWidgets('nothing is allowed half read', (tester) async {
    final detail = List.generate(30, (i) => 'step $i').join('\n');
    await show(tester, wants(detail));
    expect(find.text('Allow'), findsNothing);
    expect(find.textContaining('Always allow'), findsNothing);
    expect(find.text('There is more of it'), findsOneWidget);
    expect(find.text('Deny'), findsOneWidget);
    final short = tester.getSize(find.text(detail)).height;
    await tap(tester, 'Read it all first');
    await tester.pump(const Duration(milliseconds: 510));
    expect(tester.getSize(find.text(detail)).height, greaterThan(short * 3));
    expect(tester.widget<Text>(find.text(detail)).maxLines, isNull);
    // the yes stands under the last line of it
    expect(tester.getTopLeft(find.text('Allow')).dy, greaterThan(tester.getBottomLeft(find.text(detail)).dy));
    await tap(tester, 'Allow');
    expect(said.single, isA<Allow>());
  });

  testWidgets('a second tap at the same place allows nothing: what moved there is not heard for half a second', (tester) async {
    for (final width in [390.0, 800.0]) {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      said.clear();
      await show(tester, wants(List.generate(10, (i) => 'step $i').join('\n'), id: 'w$width'));
      await tester.ensureVisible(find.text('Read it all first'));
      await tester.pump();
      final more = tester.getRect(find.text('Read it all first')), at = Offset(more.center.dx + 100, more.center.dy);
      await tester.tapAt(at);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Allow'), findsOneWidget);
      await tester.tapAt(at);
      await tester.tap(find.text('Allow'));
      await tester.pump();
      expect(said, isEmpty, reason: '$width');
      await tester.pump(const Duration(milliseconds: 510));
      await tap(tester, 'Allow');
      expect(said.single, isA<Allow>());
    }
  });

  testWidgets('a reason opens and closes under the finger: a second tap sends no answer', (tester) async {
    await show(tester, approvalAsk());
    await tap(tester, 'Deny with a reason');
    await tap(tester, 'Deny');
    expect(said, isEmpty);
    await tester.pump(const Duration(milliseconds: 510));
    await tester.ensureVisible(find.byIcon(Icons.chevron_left));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pump();
    await tap(tester, 'Allow');
    expect(said, isEmpty);
  });

  testWidgets('a long question: its choices do not hear the tap that opened it', (tester) async {
    final m = menuAsk();
    await show(
      tester,
      AskCard(id: 'm', kind: AskKind.menu, chat: 'x', question: List.generate(12, (i) => 'line $i').join('\n'), options: m.options, menu: m.menu),
    );
    await tap(tester, 'Read all of it');
    await tap(tester, 'Blue');
    expect(said, isEmpty);
    await tester.pump(const Duration(milliseconds: 510));
    await tap(tester, 'Blue');
    expect(said, hasLength(1));
  });

  testWidgets('one answer, however often one presses; and again when it did not arrive', (tester) async {
    wait = Completer();
    await show(tester, approvalAsk());
    await tap(tester, 'Allow');
    await tap(tester, 'Allow');
    await tap(tester, 'Deny');
    expect(said, hasLength(1));
    wait!.complete();
    await tester.pump();
    await tap(tester, 'Deny');
    expect(said.last, isA<Deny>());
  });

  testWidgets('without a line it can be read and not answered', (tester) async {
    await show(tester, approvalAsk(), isOff: true);
    await tap(tester, 'Allow');
    expect(said, isEmpty);
    expect(find.text('You can answer once it is connected'), findsOneWidget);
    expect(find.textContaining('rm -r build'), findsOneWidget);
  });

  testWidgets('a question: a choice, words of one\'s own, cancel', (tester) async {
    await show(tester, menuAsk());
    expect(find.text('like the garden gate'), findsOneWidget);
    await tap(tester, 'Blue');
    expect((said.single as Choose).option, 2);
    await tap(tester, 'Type something');
    expect(said, hasLength(1));
    await tap(tester, 'Send this answer');
    expect(said, hasLength(1), reason: 'there are no words yet');
    await tester.enterText(find.byType(TextField), 'red');
    await tester.pumpAndSettle();
    await tap(tester, 'Send this answer');
    expect(((said.last as Choose).option, (said.last as Choose).text), (3, 'red'));
    await tap(tester, 'Cancel');
    expect(said.last, isA<CancelAsk>());
  });

  testWidgets('a question with boxes: ticks send nothing, the button sends them', (tester) async {
    await show(tester, menuAsk(isSeveral: true));
    expect(find.text('Send 1 answer'), findsOneWidget, reason: 'green is ticked already');
    await tap(tester, 'Blue');
    expect(said, isEmpty);
    await tap(tester, 'Send 2 answers');
    expect((said.single as ChooseSeveral).options, [1, 2]);
    await tap(tester, 'Blue');
    await tap(tester, 'Green');
    await tap(tester, 'Send the answer');
    expect(said, hasLength(1), reason: 'nothing is ticked');
  });

  testWidgets('the clock runs only while somebody can see it', (tester) async {
    await show(tester, approvalAsk(until: DateTime.now().add(const Duration(minutes: 9))), above: 2000);
    final clock = find.textContaining('Without an answer it is a no in');
    Future<int> drawn() async {
      var n = 0;
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(seconds: 1));
        if (tester.binding.hasScheduledFrame) n++;
      }
      return n;
    }

    // a clock that runs asks for a picture with every second
    Future<bool> runs() async {
      final before = tester.widget(clock);
      await tester.pump(const Duration(seconds: 1));
      return !identical(before, tester.widget(clock));
    }

    expect(clock, findsOneWidget);
    expect(await runs(), isFalse);
    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -1900));
    await tester.pumpAndSettle();
    expect(await runs(), isTrue);
    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, 1900));
    await tester.pumpAndSettle();
    expect(await runs(), isFalse);
    expect(await drawn(), 0);
    expect(find.byType(Pill), findsWidgets);
  });
}
